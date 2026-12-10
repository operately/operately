defmodule Operately.Support.ResourceHub.Deletion do
  alias Operately.Activities.Activity
  alias Operately.Repo
  alias Operately.Support.Features.ResourceHubSteps, as: Steps
  alias Operately.Support.Features.UI
  alias OperatelyWeb.Paths

  defmacro __using__(_opts) do
    quote do
      import Operately.Support.ResourceHub.Deletion
    end
  end

  def delete_resource_from_nodes_list(ctx, resource_name, type) do
    ctx
    |> Steps.visit_resource_hub_page()
    |> Steps.delete_resource({resource_name, type})
    |> Steps.confirm_deletion()
    |> Steps.assert_resource_deleted(resource_name)
  end

  def delete_resource_and_assert_activity_removed(ctx, resource_name, type) do
    activity = Repo.get_by!(Activity, author_id: ctx.creator.id, action: "resource_hub_#{type}_created")
    selector = ~s([data-activity-id="#{Paths.activity_id(activity)}"])
    space_feed = Paths.space_path(ctx.company, ctx.space)
    company_feed = Paths.feed_path(ctx.company)

    ctx
    |> UI.visit(space_feed)
    |> UI.assert_has(css: selector)
    |> UI.visit(company_feed)
    |> UI.assert_has(css: selector)
    |> delete_resource_from_nodes_list(resource_name, type)
    |> UI.visit(space_feed)
    |> UI.assert_has(testid: "space-feed")
    |> UI.refute_has(css: selector)
    |> UI.visit(company_feed)
    |> UI.assert_has(testid: "company-feed")
    |> UI.refute_has(css: selector)
  end

  def delete_resource_redirects_to_resource_hub(ctx, hub_name) do
    ctx
    |> Steps.delete_resource()
    |> Steps.confirm_deletion()
    |> Steps.assert_page_is_resource_hub_root(name: hub_name)
    |> Steps.assert_zero_state(hub_name)
  end

  def delete_resource_redirects_to_folder(ctx) do
    ctx
    |> Steps.delete_resource()
    |> Steps.confirm_deletion()
    |> Steps.assert_page_is_folder_root(folder_key: :folder)
    |> Steps.assert_zero_folder_state()
  end
end
