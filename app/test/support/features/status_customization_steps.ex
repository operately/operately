defmodule Operately.Support.Features.StatusCustomizationSteps do
  use Operately.FeatureCase

  alias Operately.Support.Features.UI
  alias OperatelyWeb.Paths
  alias Wallaby.Query

  step :setup_project, ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space, name: "Product Space")
    |> Factory.add_space_member(:champion, :space, name: "Casey Champion")
    |> Factory.add_project(:project, :space, name: "Status Customization", champion: :champion)
    |> Factory.add_project_milestone(:milestone, :project, title: "Kickoff")
    |> Factory.log_in_person(:champion)
  end

  step :given_task_exists, ctx, opts \\ [] do
    name = Keyword.get(opts, :name, "Task #{System.unique_integer([:positive])}")
    key = Keyword.get(opts, :as, :task)

    ctx
    |> Factory.add_project_task(key, :milestone, name: name, project_id: ctx.project.id)
  end

  step :visit_project_tasks, ctx do
    ctx
    |> UI.visit(Paths.project_path(ctx.company, ctx.project))
    |> UI.click(testid: "tab-tasks")
    |> UI.assert_has(testid: "tasks-board")
  end

  step :visit_project_kanban, ctx do
    ctx
    |> UI.visit(Paths.project_path(ctx.company, ctx.project))
    |> UI.click(testid: "tab-tasks")
    |> switch_to_board_view()
  end

  step :switch_to_board_view, ctx do
    ctx
    |> UI.click(testid: "display-menu-trigger")
    |> UI.click(testid: "display-menu-option-board")
    |> UI.assert_has(testid: "kanban-board")
  end

  step :switch_to_list_view, ctx do
    ctx
    |> UI.click(testid: "display-menu-trigger")
    |> UI.click(testid: "display-menu-option-list")
    |> UI.assert_has(testid: "tasks-board")
  end

  step :open_manage_statuses, ctx do
    ctx
    |> UI.click(css: "button[aria-label=\"Settings\"]")
    |> UI.click_text("Manage statuses")
    |> UI.sleep(200)
  end

  step :add_custom_status, ctx, label: label, color: color do
    ctx
    |> UI.click_button("Add status")
    |> UI.fill(testid: "status-label-input-4", with: label)
    |> UI.click(testid: "status-color-picker-4")
    |> UI.click(testid: "status-appearance-option-#{color}")
    |> Map.put(:custom_status, %{label: label, value: status_value(label), color: color})
  end

  step :recolor_status, ctx, index: index, color: color do
    ctx
    |> UI.click(testid: "status-color-picker-#{index}")
    |> UI.click(testid: "status-display-color-#{color}")
  end

  step :assert_orange_list_icon, ctx do
    UI.assert_has(ctx, css: "[data-test-id='task-status'] svg.text-orange-600")
  end

  step :rename_status, ctx, old_label: old_label, new_label: new_label do
    ctx
    |> UI.fill(status_input_with_label(old_label), with: new_label)
    |> Map.put(:renamed_status, %{from: old_label, to: new_label})
  end

  step :remove_last_status, ctx do
    UI.click(ctx, testid: "remove-status-4")
  end

  step :remove_status_at_index, ctx, index: index do
    UI.click(ctx, testid: "remove-status-#{index}")
  end

  step :select_replacement_for_deleted_status, ctx, deleted_label: deleted_label, replacement_value: replacement_value do
    project = reload_project(ctx)
    deleted_status = Enum.find(project.task_board.task_statuses, &(&1.label == deleted_label))

    assert deleted_status, "Expected to find status #{deleted_label} but none matched"

    ctx
    |> UI.assert_has(testid: "deleted-statuses-section")
    |> UI.click(testid: "deleted-status-replacement-#{deleted_status.id}")
    |> UI.click(testid: UI.testid(["status-option", replacement_value]))
    |> UI.sleep(200)
  end

  step :save_status_changes, ctx do
    ctx
    |> UI.click_button("Save changes")
    |> UI.refute_has(css: "div[role=\"dialog\"]")
  end

  step :assert_status_exists, ctx, label: label, color: color do
    assert_status(ctx, label, color)
  end

  step :assert_status_absent, ctx, label: label do
    project = wait_until_project(ctx, fn project -> !Enum.any?(project.task_board.task_statuses, &(&1.label == label)) end)

    Map.put(ctx, :project, project)
  end

  step :open_task_from_tasks_board, ctx, task_key \\ :task do
    task = Map.fetch!(ctx, task_key)

    ctx
    |> UI.click_text(task.name)
    |> UI.assert_text(task.name)
  end

  step :change_task_status_on_task_page, ctx, opts do
    current_label = Keyword.fetch!(opts, :current_label)
    new_value = Keyword.fetch!(opts, :new_value)

    ctx
    |> UI.find(UI.query(testid: "task-header"), fn el ->
      UI.click_text(el, current_label)
    end)
    |> UI.click(testid: UI.testid(["status-option", new_value]))
    |> UI.sleep(400)
  end

  step :assert_task_status, ctx, label: label do
    task = Map.fetch!(ctx, :task)
    task = Operately.Repo.get!(Operately.Tasks.Task, task.id)

    assert task.task_status
    assert task.task_status.label == label

    Map.put(ctx, :task, task)
  end

  step :assert_task_status_color, ctx, color: color do
    task = Map.fetch!(ctx, :task)
    task = Operately.Repo.get!(Operately.Tasks.Task, task.id)

    assert task.task_status
    assert task.task_status.color == color

    Map.put(ctx, :task, task)
  end

  step :open_status_selector_on_task_page, ctx, label: label do
    ctx
    |> UI.find(UI.query(testid: "task-header"), fn el ->
      UI.click_text(el, label)
    end)
  end

  step :assert_status_option_absent, ctx, value: value do
    ctx |> UI.refute_has(testid: UI.testid(["status-option", value]))
  end

  step :close_status_selector, ctx do
    ctx |> UI.send_keys([:escape]) |> UI.sleep(200)
  end

  step :assert_task_status_visible, ctx, label: label do
    ctx |> UI.assert_text(label)
  end

  step :assert_kanban_column_visible, ctx, status: status_value do
    ctx |> UI.assert_has(testid: "kanban-column-#{status_value}")
  end

  step :refute_kanban_column_visible, ctx, status: status_value do
    ctx
    |> UI.sleep(300)
    |> UI.refute_has(testid: "kanban-column-#{status_value}")
  end

  step :assert_task_in_kanban_column, ctx, task: task_name, column: status_value do
    ctx
    |> UI.find(UI.query(testid: "kanban-column-#{status_value}"), fn el ->
      UI.assert_text(el, task_name)
    end)
  end

  def status_value(label) do
    label
    |> String.downcase()
    |> String.replace(~r/\s+/, "_")
  end

  defp status_input_with_label(label) do
    Query.css("div[role=\"dialog\"] input[value=\"#{label}\"]")
  end

  defp reload_project(ctx) do
    Operately.Repo.get!(Operately.Projects.Project, ctx.project.id)
    |> Operately.Repo.preload(:task_board)
  end

  defp assert_status(ctx, label, color) do
    project =
      wait_until_project(ctx, fn project ->
        Enum.any?(project.task_board.task_statuses, &(&1.label == label && (is_nil(color) || &1.color == color)))
      end)

    status = Enum.find(project.task_board.task_statuses, &(&1.label == label))
    assert status, "Expected to find status #{label} but none matched"
    if color, do: assert(status.color == color)

    Map.put(ctx, :project, project)
  end

  defp wait_until_project(ctx, condition, attempts \\ [50, 100, 200, 400, 800, 1600]) do
    project = reload_project(ctx)

    cond do
      condition.(project) ->
        project

      attempts == [] ->
        flunk("Timed out waiting for project status change")

      true ->
        [delay | remaining] = attempts
        :timer.sleep(delay)
        wait_until_project(ctx, condition, remaining)
    end
  end
end
