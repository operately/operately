defmodule OperatelyEmail.Cron.Assignments do
  use Oban.Worker, queue: :mailer

  import Ecto.Query

  alias Operately.I18n.EffectiveLanguage
  alias Operately.People.Person
  alias Operately.Repo
  alias OperatelyEmail.Emails.AssignmentsEmail

  require Logger

  @batch_size 100

  @impl Oban.Worker
  def perform(_) do
    Date.utc_today()
    |> send_mode()
    |> send_assignments()
  end

  def send_assignments(mode \\ :baseline_and_reminders) do
    recipients_query()
    |> select([p], struct(p, [:id, :language]))
    |> Repo.all()
    |> Enum.chunk_every(@batch_size)
    |> Enum.each(&send_batch(&1, mode))

    :ok
  end

  def send_mode(%Date{} = date) do
    if workday?(date), do: :baseline_and_reminders, else: :explicit_reminders_only
  end

  defp send_batch(recipients, mode) do
    ids = Enum.map(recipients, & &1.id)
    refreshed_people = refresh_recipients(ids)

    Enum.each(recipients, fn recipient ->
      case Map.fetch(refreshed_people, recipient.id) do
        {:ok, person} -> send_assignment(recipient, person, mode)
        :error -> :ok
      end
    end)
  end

  defp refresh_recipients(ids) do
    from(p in Person,
      where: p.id in ^ids,
      left_join: c in assoc(p, :company),
      preload: [company: c]
    )
    |> Person.scope_active()
    |> Repo.all()
    |> Map.new(&{&1.id, &1})
  end

  defp send_assignment(recipient, person, mode) do
    EffectiveLanguage.with_locale(recipient, fn ->
      case AssignmentsEmail.send_to_refreshed_person(person, mode: mode) do
        {:error, reason} -> Logger.error("Error sending assignments for person #{person.id}: #{inspect(reason)}")
        _ -> :ok
      end
    end)
  rescue
    e -> Logger.error("Error in OperatelyEmail.Cron.Assignments: #{inspect(e)}")
  end

  def people_who_want_assignment_emails do
    recipients_query()
    |> Repo.all()
    |> Repo.preload([:account])
    |> Repo.preload([:company])
  end

  defp recipients_query do
    from(
      p in Person,
      inner_join: a in assoc(p, :account),
      where: not is_nil(a.email),
      where: fragment("COALESCE((?->'notifications'->>'notify_about_assignments')::boolean, true)", p.preferences)
    )
    |> Person.scope_active()
  end

  def is_workday? do
    workday?(Date.utc_today())
  end

  defp workday?(date) do
    Date.day_of_week(date) in [1, 2, 3, 4, 5]
  end
end
