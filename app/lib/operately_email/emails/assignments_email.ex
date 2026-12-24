defmodule OperatelyEmail.Emails.AssignmentsEmail do
  use Gettext, backend: OperatelyWeb.Gettext
  import OperatelyEmail.Mailers.NotificationMailer

  alias Operately.Assignments.{Loader, Assignment}
  alias Operately.Companies.Company
  alias Operately.People.Person
  alias Operately.Tasks.Reminder
  alias Operately.Repo
  alias OperatelyWeb.Paths

  require Ecto.Query
  require Logger

  @due_soon_window_in_days 1
  @far_future_tuple {9999, 12, 31}
  @due_status_rank %{overdue: 0, due_today: 1, due_soon: 2, upcoming: 3, none: 4}

  #
  # Sending out an email to remind people of their assignments.
  # The scheduler of this email is located in OperatelyEmail.Cron.Assignments
  #

  def send(person, opts \\ []) do
    person = Repo.reload(person)

    if Person.active?(person) do
      person
      |> Repo.preload(:company)
      |> send_to_refreshed_person(opts)
    else
      :skip
    end
  end

  @doc "Builds a digest with the preloaded company and rechecks membership before delivery."
  def send_to_refreshed_person(%Person{company: company} = person, opts) when is_struct(company, Company) or is_nil(company) do
    case load_assignments_payload(person, company, opts) do
      {:ok, %{template: template, assigns: assigns}} ->
        email =
          company
          |> new()
          |> from("Operately")
          |> subject(gettext("%{company_name}: Your work for today", company_name: company.name))
          |> assign(:company, company)

        email =
          Enum.reduce(assigns, email, fn {key, value}, acc ->
            assign(acc, key, value)
          end)

        case active_recipient(person.id, company.id) do
          nil -> :skip
          recipient -> email |> to(recipient) |> render(template)
        end

      :no_assignments ->
        Logger.info("No assignments for #{person.full_name}")

      {:error, _} = error ->
        error
    end
  end

  defp active_recipient(person_id, company_id) do
    Ecto.Query.from(p in Person,
      where: p.id == ^person_id and p.company_id == ^company_id and not is_nil(p.email),
      select: map(p, [:email, :account_id])
    )
    |> Person.scope_active()
    |> Repo.one()
  end

  defp load_assignments_payload(_person, nil, _opts), do: :no_assignments

  defp load_assignments_payload(person, company, opts) do
    with {:ok, assignments} <- load_assignments(person, company) do
      categorized = categorize_assignments(assignments, Keyword.get(opts, :mode, :baseline_and_reminders))

      if Enum.empty?(categorized.urgent_groups) do
        :no_assignments
      else
        {:ok,
         %{
           template: "assignments",
           assigns: %{
             urgent_groups: categorized.urgent_groups
           }
         }}
      end
    end
  end

  defp load_assignments(person, company) do
    case Loader.load(person, company) do
      [] -> :no_assignments
      assignments -> {:ok, assignments}
    end
  catch
    :exit, :timeout -> {:error, :assignment_load_timeout}
  end

  defp categorize_assignments(assignments, mode) do
    enriched =
      assignments
      |> Enum.map(&enrich_assignment/1)
      |> Enum.map(&assign_category(&1, mode))

    due_soon_assignments = Enum.filter(enriched, &(&1.category == :due_soon))
    review_assignments = Enum.filter(enriched, &(&1.category == :needs_review))
    urgent_assignments = due_soon_assignments ++ review_assignments

    urgent_groups = group_assignments_by_origin(urgent_assignments)

    %{
      urgent_groups: urgent_groups
    }
  end

  defp enrich_assignment(%Assignment{} = assignment) do
    due_date = normalize_due_date(assignment.due)
    {due_status, due_status_label} = resolve_due_status(due_date)

    assignment
    |> Map.from_struct()
    |> Map.put(:origin, format_origin(assignment.origin))
    |> Map.put(:due_date, due_date)
    |> Map.put(:due_status, due_status)
    |> Map.put(:due_status_label, due_status_label)
    |> Map.put(:display_label, display_label(assignment))
    |> Map.put(:url, Paths.to_url(assignment.path))
  end

  # Keep API-provided labels and identifiers unchanged; localize only email presentation.
  defp display_label(%Assignment{type: :check_in, role: :owner}), do: gettext("Submit weekly check-in")
  defp display_label(%Assignment{type: :check_in, role: :reviewer}), do: gettext("Review weekly check-in")
  defp display_label(%Assignment{type: :goal_update, role: :owner}), do: gettext("Submit goal progress update")
  defp display_label(%Assignment{type: :goal_update, role: :reviewer}), do: gettext("Review goal progress update")
  defp display_label(%Assignment{type: :project_retrospective}), do: gettext("Review project retrospective")
  defp display_label(%Assignment{type: :goal_retrospective}), do: gettext("Review goal retrospective")
  defp display_label(%Assignment{type: :kpi_update, name: name}), do: gettext("Log update for %{name}", name: name)
  defp display_label(assignment), do: assignment.action_label || assignment.name

  defp assign_category(assignment, :explicit_reminders_only) do
    category =
      if explicit_task_reminder_due?(assignment) do
        :due_soon
      else
        :none
      end

    add_assignment_display_details(assignment, category)
  end

  defp assign_category(assignment, _mode) do
    assign_category(assignment)
  end

  defp assign_category(assignment) do
    category =
      cond do
        assignment.role == :reviewer -> :needs_review
        task_assignment?(assignment) -> task_assignment_category(assignment)
        due_soon?(assignment.due_status) -> :due_soon
        upcoming?(assignment.due_status) -> :upcoming
        true -> :none
      end

    add_assignment_display_details(assignment, category)
  end

  defp add_assignment_display_details(assignment, category) do
    assignment
    |> Map.put(:category, category)
    |> Map.put(:badge_label, assignment.due_status_label)
    |> Map.put(:detail_labels, detail_labels(assignment))
  end

  defp group_assignments_by_origin([]), do: []

  defp group_assignments_by_origin(assignments) do
    assignments
    |> Enum.group_by(fn assignment ->
      "#{assignment.origin.type}:#{assignment.origin.id}"
    end)
    |> Enum.map(fn {_key, grouped} ->
      sorted_assignments = Enum.sort_by(grouped, &assignment_sort_key/1)
      first = List.first(sorted_assignments)

      %{
        origin: first.origin,
        assignments: sorted_assignments
      }
    end)
    |> Enum.sort_by(&group_sort_key/1)
  end

  defp normalize_due_date(%Date{} = date), do: date
  defp normalize_due_date(%DateTime{} = datetime), do: DateTime.to_date(datetime)
  defp normalize_due_date(%NaiveDateTime{} = datetime), do: NaiveDateTime.to_date(datetime)
  defp normalize_due_date(_), do: nil

  defp format_origin(origin) do
    origin
    |> Map.from_struct()
    |> Map.put(:url, Paths.to_url(origin.path))
  end

  defp assignment_sort_key(assignment) do
    due_tuple =
      case assignment.due_date do
        nil -> @far_future_tuple
        %Date{} = date -> Date.to_erl(date)
      end

    {
      rank(assignment.due_status),
      due_tuple,
      String.downcase(assignment.action_label || assignment.name || "")
    }
  end

  defp group_sort_key(%{assignments: []}) do
    {{rank(:none), @far_future_tuple, ""}, ""}
  end

  defp group_sort_key(%{assignments: [first | _], origin: origin}) do
    {assignment_sort_key(first), String.downcase(origin.name || "")}
  end

  defp resolve_due_status(nil), do: {:none, gettext("No due date")}

  defp resolve_due_status(%Date{} = due_date) do
    today = Date.utc_today()
    diff = Date.diff(due_date, today)

    cond do
      diff < 0 ->
        days = abs(diff)
        label = ngettext("Overdue by 1 day", "Overdue by %{count} days", days)
        {:overdue, label}

      diff == 0 ->
        {:due_today, gettext("Due today")}

      diff == 1 ->
        {:due_soon, gettext("Due tomorrow")}

      diff <= @due_soon_window_in_days ->
        {:due_soon, ngettext("Due in 1 day", "Due in %{count} days", diff)}

      true ->
        {:upcoming, ngettext("Due in 1 day", "Due in %{count} days", diff)}
    end
  end

  defp due_soon?(:overdue), do: true
  defp due_soon?(:due_today), do: true
  defp due_soon?(:due_soon), do: true
  defp due_soon?(_), do: false

  defp task_assignment?(assignment), do: assignment.type in [:project_task, :space_task]

  defp explicit_task_reminder_due?(assignment) when is_list(assignment.reminders) and assignment.reminders != [] do
    task_assignment?(assignment) and task_reminder_due?(assignment)
  end

  defp explicit_task_reminder_due?(_assignment), do: false

  defp detail_labels(assignment) do
    [reminder_detail_label(assignment), assignment.due_status_label]
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq()
  end

  defp reminder_detail_label(assignment) do
    if explicit_task_reminder_due?(assignment), do: gettext("Reminder for today")
  end

  defp task_assignment_category(assignment) when is_list(assignment.reminders) and assignment.reminders != [] do
    if task_reminder_due?(assignment), do: :due_soon, else: :none
  end

  defp task_assignment_category(assignment) do
    cond do
      due_soon?(assignment.due_status) -> :due_soon
      upcoming?(assignment.due_status) -> :upcoming
      true -> :none
    end
  end

  defp task_reminder_due?(assignment) do
    Reminder.due_today?(assignment.due_date, assignment.reminders)
  end

  defp upcoming?(:upcoming), do: true
  defp upcoming?(:none), do: true
  defp upcoming?(_), do: false

  defp rank(status), do: Map.fetch!(@due_status_rank, status)
end
