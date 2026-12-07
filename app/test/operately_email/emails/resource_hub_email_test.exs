defmodule OperatelyEmail.Emails.ResourceHubEmailTest do
  use Operately.DataCase

  alias Operately.Support.QueryCounter
  alias OperatelyEmail.Emails.ResourceHubEmail

  @sources ~w(resource_files resource_nodes resource_folders resource_hubs groups projects goals)

  for owner_kind <- [:space, :project, :goal] do
    test "loads files and their #{owner_kind} owner in a bounded number of queries" do
      assert_bulk_loading(unquote(owner_kind))
    end
  end

  defp assert_bulk_loading(owner_kind) do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> add_owner(owner_kind)
      |> Factory.add_resource_hub(:hub, :owner, :creator)
      |> Factory.add_folder(:folder, :hub)
      |> Factory.add_file(:first, :hub, folder: :folder)
      |> Factory.add_file(:second, :hub, folder: :folder)
      |> Factory.add_file(:third, :hub, folder: :folder)

    all_ids = [ctx.first.id, ctx.second.id, ctx.third.id]
    {[_file], single_counts} = load_with_query_counts([ctx.first.id])
    {files, batch_counts} = load_with_query_counts(all_ids)

    assert batch_counts == single_counts
    assert MapSet.new(files, & &1.id) == MapSet.new(all_ids)

    for file <- files do
      case owner_kind do
        :space ->
          assert file.resource_hub.space.id == ctx.owner.id

        :project ->
          assert file.resource_hub.project.id == ctx.owner.id
          assert file.resource_hub.project.group.id == ctx.space.id

        :goal ->
          assert file.resource_hub.goal.id == ctx.owner.id
          assert file.resource_hub.goal.group.id == ctx.space.id
      end
    end
  end

  defp add_owner(ctx, :space), do: Map.put(ctx, :owner, ctx.space)
  defp add_owner(ctx, :project), do: Factory.add_project(ctx, :owner, :space)
  defp add_owner(ctx, :goal), do: Factory.add_goal(ctx, :owner, :space)

  defp load_with_query_counts(ids) do
    {:ok, result} = Repo.transaction(fn -> QueryCounter.count_selects(@sources, fn -> ResourceHubEmail.load_files(ids) end) end)
    result
  end

  test "returns a nil hub when the node or hub is missing" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_resource_hub(:hub, :space, :creator)
      |> Factory.add_file(:deleted_node_file, :hub)
      |> Factory.add_file(:missing_hub_file, :hub)

    Repo.soft_delete!(Repo.get!(Operately.ResourceHubs.Node, ctx.deleted_node_file.node_id))

    from(node in Operately.ResourceHubs.Node, where: node.id == ^ctx.missing_hub_file.node_id)
    |> Repo.update_all(set: [resource_hub_id: nil])

    ids = [ctx.deleted_node_file.id, ctx.missing_hub_file.id]
    files = ResourceHubEmail.load_files(ids)
    assert MapSet.new(files, &{&1.id, &1.resource_hub}) == MapSet.new(ids, &{&1, nil})
  end
end
