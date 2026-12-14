defmodule OperatelyEmail.Cron.DailySummary do
  use Oban.Worker, queue: :mailer

  import Ecto.Query

  alias Operately.Notifications.BufferedEmailPolicy
  alias Operately.Notifications.DigestItems
  alias Operately.Notifications.Notification
  alias Operately.People.Account
  alias Operately.People.Person
  alias Operately.Repo
  alias OperatelyEmail.Mailers.DigestMailer

  require Logger
  @default_timezone "Etc/UTC"
  @default_daily_summary_delivery_time Operately.People.Preferences.Notifications.default_daily_summary_delivery_time()

  # Stay below PostgreSQL's bind parameter limit even when every job field is set.
  @job_batch_size 1_000

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"person_id" => person_id}}) do
    deliver_daily_summary(person_id)
  end

  def perform(_) do
    send_daily_summaries()
  end

  def send_daily_summaries(now_utc \\ current_utc_time()) do
    people_with_daily_summary_schedule(now_utc)
    |> Stream.chunk_every(@job_batch_size)
    |> Enum.each(&enqueue_daily_summary_batch/1)

    :ok
  end

  def deliver_daily_summary(person_id, now_utc \\ current_utc_time()) do
    case find_eligible_person(person_id) do
      nil ->
        :ok

      person ->
        start_at = DateTime.add(now_utc, -24, :hour) |> DateTime.to_naive()
        end_at = DateTime.to_naive(now_utc)
        send_daily_summary(person, start_at, end_at)
    end
  end

  def people_who_want_daily_summary_emails do
    from(
      p in Person,
      inner_join: a in Account,
      on: p.account_id == a.id,
      inner_join: c in assoc(p, :company),
      where: not is_nil(a.email),
      where: not is_nil(p.email),
      where: fragment("COALESCE((?->'notifications'->>'send_daily_summary')::boolean, true)", p.preferences),
      preload: [account: a, company: c]
    )
    |> Person.scope_active()
    |> Repo.all()
  end

  def people_with_daily_summary_schedule(now_utc \\ current_utc_time()) do
    now_utc = DateTime.truncate(now_utc, :second)

    # Compute each person's "now" in local time and their configured delivery clock time.
    # We validate timezone names against pg_timezone_names and fall back to UTC when invalid.
    base_query =
      from(
        p in Person,
        inner_join: a in Account,
        on: p.account_id == a.id,
        where: not is_nil(a.email),
        where: not is_nil(p.email),
        where: fragment("COALESCE((?->'notifications'->>'send_daily_summary')::boolean, true)", p.preferences),
        select: %{
          person_id: p.id,
          local_now:
            fragment(
              "timezone(CASE WHEN EXISTS (SELECT 1 FROM pg_timezone_names tzn WHERE tzn.name = ?) THEN ? ELSE ? END, ?)",
              p.timezone,
              p.timezone,
              ^@default_timezone,
              ^now_utc
            ),
          delivery_time:
            fragment(
              "COALESCE((?->'notifications'->>'daily_summary_delivery_time'), ?)::time",
              p.preferences,
              ^@default_daily_summary_delivery_time
            )
        }
      )
      |> Person.scope_active()

    # Convert local "now" and local delivery clock time into seconds until the next delivery.
    # If today's time already passed, schedule for tomorrow at the same local time.
    from(row in subquery(base_query),
      select: %{
        person_id: row.person_id,
        schedule_in_seconds:
          type(
            fragment(
              "floor(extract(epoch from (CASE WHEN (date_trunc('day', ?) + ?) >= ? THEN (date_trunc('day', ?) + ?) - ? ELSE (date_trunc('day', ?) + ? + interval '1 day') - ? END)))",
              row.local_now,
              row.delivery_time,
              row.local_now,
              row.local_now,
              row.delivery_time,
              row.local_now,
              row.local_now,
              row.delivery_time,
              row.local_now
            ),
            :integer
          )
      }
    )
    |> Repo.all()
  end

  defp send_daily_summary(person, start_at, end_at) do
    Operately.I18n.EffectiveLanguage.with_locale(person, fn ->
      notifications = notifications_for_window(person.id, start_at, end_at)
      {digest_items, _notifications_with_digest_items} = DigestItems.build(notifications, person)

      case digest_items do
        [] ->
          :ok

        _ ->
          case DigestMailer.send_daily_summary(person, digest_items) do
            {:ok, _result} ->
              :ok

            {:error, reason} ->
              Logger.error("Error sending daily summary for person #{person.id}: #{inspect(reason)}")
          end
      end
    end)
  end

  defp notifications_for_window(person_id, start_at, end_at) do
    from(
      n in Notification,
      where: n.person_id == ^person_id,
      where: n.inserted_at >= ^start_at and n.inserted_at <= ^end_at,
      join: activity in assoc(n, :activity),
      where: activity.action not in ^BufferedEmailPolicy.bypass_actions(),
      preload: [activity: activity],
      order_by: [asc: n.inserted_at]
    )
    |> Repo.all()
  end

  defp current_utc_time do
    DateTime.utc_now() |> DateTime.truncate(:second)
  end

  defp enqueue_daily_summary_batch(schedules) do
    schedules
    |> Enum.flat_map(&build_daily_summary_job/1)
    |> insert_daily_summary_batch()
  end

  defp build_daily_summary_job(%{person_id: person_id, schedule_in_seconds: schedule_in_seconds}) do
    schedule_in_seconds = trunc(max(schedule_in_seconds, 0))

    case __MODULE__.new(%{person_id: person_id}, schedule_in: schedule_in_seconds) do
      %Ecto.Changeset{valid?: true} = changeset ->
        [{person_id, changeset}]

      %Ecto.Changeset{errors: errors} ->
        log_enqueue_failure(person_id, errors)
        []
    end
  rescue
    error ->
      log_enqueue_failure(person_id, error)
      []
  end

  defp insert_daily_summary_batch([]), do: :ok

  defp insert_daily_summary_batch(jobs) do
    changesets = Enum.map(jobs, fn {_person_id, changeset} -> changeset end)
    job_count = length(jobs)
    inserted_count = length(Oban.insert_all(changesets))

    if inserted_count < job_count do
      Logger.error("Enqueued only #{inserted_count} of #{job_count} daily summaries in batch")
    end
  rescue
    error ->
      Logger.error("Failed to enqueue batch of #{length(jobs)} daily summaries: #{Exception.message(error)}")

      if job_constraint_violation?(error) do
        Enum.each(jobs, &insert_daily_summary_job/1)
      end
  end

  # A constraint violation on oban_jobs rolls back the entire insert statement.
  defp job_constraint_violation?(%Postgrex.Error{postgres: %{table: "oban_jobs", code: code}}) do
    code in [:check_violation, :not_null_violation, :foreign_key_violation, :unique_violation, :exclusion_violation]
  end

  defp job_constraint_violation?(_error), do: false

  defp insert_daily_summary_job({person_id, changeset}) do
    case Oban.insert(changeset) do
      {:ok, _job} ->
        :ok

      {:error, reason} ->
        log_enqueue_failure(person_id, reason)
    end
  rescue
    error -> log_enqueue_failure(person_id, error)
  end

  defp log_enqueue_failure(person_id, reason) do
    Logger.error("Failed to enqueue daily summary for person #{person_id}: #{inspect(reason)}")
  end

  defp find_eligible_person(person_id) do
    person =
      Person
      |> Repo.get(person_id)
      |> case do
        nil -> nil
        person -> Repo.preload(person, [:account, :company])
      end

    if eligible_person?(person), do: person, else: nil
  end

  defp eligible_person?(person = %Person{}) do
    Person.active?(person) and Person.send_daily_summary?(person)
  end

  defp eligible_person?(_), do: false
end
