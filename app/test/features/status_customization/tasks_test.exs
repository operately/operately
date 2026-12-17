defmodule Operately.Features.StatusCustomization.TasksTest do
  use Operately.FeatureCase

  alias Operately.Support.Features.StatusCustomizationSteps, as: Steps

  setup ctx do
    {:ok, Steps.setup_project(ctx)}
  end

  feature "recoloring a status updates the list icon for existing tasks", ctx do
    ctx
    |> Steps.given_task_exists()
    |> Steps.visit_project_tasks()
    |> Steps.open_manage_statuses()
    |> Steps.recolor_status(index: 0, color: :orange)
    |> Steps.save_status_changes()
    |> Steps.assert_orange_list_icon()
    |> Steps.visit_project_tasks()
    |> Steps.assert_orange_list_icon()
    |> Steps.assert_task_status_color(color: :gray)
  end

  feature "custom statuses can be used in tasks", ctx do
    custom_status = %{label: "Ready for QA", color: :blue, value: Steps.status_value("Ready for QA")}

    ctx
    |> Steps.given_task_exists(name: "Review documentation")
    |> Steps.visit_project_tasks()
    |> Steps.open_manage_statuses()
    |> Steps.add_custom_status(label: custom_status.label, color: custom_status.color)
    |> Steps.save_status_changes()
    |> Steps.open_task_from_tasks_board()
    |> Steps.change_task_status_on_task_page(current_label: "Not started", new_value: custom_status.value)
    |> Steps.assert_task_status(label: custom_status.label)
    |> Steps.assert_task_status_color(color: custom_status.color)
  end

  feature "deleted custom statuses move existing tasks to a selected replacement", ctx do
    custom_status = %{label: "Ready for QA", color: :blue, value: Steps.status_value("Ready for QA")}

    ctx =
      ctx
      |> Steps.given_task_exists(name: "Review documentation")
      |> Steps.visit_project_tasks()
      |> Steps.open_manage_statuses()
      |> Steps.add_custom_status(label: custom_status.label, color: custom_status.color)
      |> Steps.save_status_changes()
      |> Steps.open_task_from_tasks_board()
      |> Steps.change_task_status_on_task_page(current_label: "Not started", new_value: custom_status.value)

    ctx =
      ctx
      |> Steps.visit_project_tasks()
      |> Steps.open_manage_statuses()
      |> Steps.remove_last_status()
      |> Steps.select_replacement_for_deleted_status(deleted_label: custom_status.label, replacement_value: "pending")
      |> Steps.save_status_changes()
      |> Steps.assert_status_absent(label: custom_status.label)

    ctx
    |> Steps.open_task_from_tasks_board()
    |> Steps.assert_task_status(label: "Not started")
    |> Steps.assert_task_status_visible(label: "Not started")
    |> Steps.open_status_selector_on_task_page(label: "Not started")
    |> Steps.assert_status_option_absent(value: custom_status.value)
    |> Steps.close_status_selector()
  end

  feature "deleted statuses move tasks to the replacement column in kanban", ctx do
    task_name = "Refactor Kanban"

    ctx
    |> Steps.given_task_exists(name: task_name)
    |> Steps.visit_project_tasks()
    # Assert task is in "In progress" column
    |> Steps.open_task_from_tasks_board()
    |> Steps.change_task_status_on_task_page(current_label: "Not started", new_value: "in-progress")
    |> Steps.visit_project_kanban()
    |> Steps.refute_kanban_column_visible(status: "unknown-status")
    |> Steps.assert_task_in_kanban_column(task: task_name, column: "in-progress")
    |> Steps.switch_to_list_view()
    # Delete "In progress" status
    |> Steps.open_manage_statuses()
    |> Steps.remove_status_at_index(index: 1)
    |> Steps.select_replacement_for_deleted_status(deleted_label: "In progress", replacement_value: "pending")
    |> Steps.save_status_changes()
    # Assert task moved to "Not started" column
    |> Steps.visit_project_kanban()
    |> Steps.refute_kanban_column_visible(status: "unknown-status")
    |> Steps.refute_kanban_column_visible(status: "in-progress")
    |> Steps.assert_task_in_kanban_column(task: task_name, column: "pending")
  end
end
