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

    one_id = [ctx.first.id]
    all_ids = [ctx.first.id, ctx.second.id, ctx.third.id]

    {:ok, {one_file, one_counts}} = Repo.transaction(fn -> QueryCounter.count_selects(@sources, fn -> ResourceHubEmail.load_files(one_id) end) end)
    {:ok, {all_files, all_counts}} = Repo.transaction(fn -> QueryCounter.count_selects(@sources, fn -> ResourceHubEmail.load_files(all_ids) end) end)

    assert MapSet.new(Enum.map(one_file, & &1.id)) == MapSet.new(one_id)
    assert MapSet.new(Enum.map(all_files, & &1.id)) == MapSet.new(all_ids)

    expected = %{"resource_files" => 1, "resource_nodes" => 1, "resource_folders" => 1, "resource_hubs" => 1, owner_source(owner_kind) => 1}
    expected = if owner_kind == :space, do: expected, else: Map.put(expected, "groups", 1)

    assert one_counts == expected
    assert all_counts == expected

    for file <- one_file ++ all_files do
      assert file.node.parent_folder.id == ctx.folder.id
      assert file.resource_hub == file.node.resource_hub
      assert file.resource_hub.id == ctx.hub.id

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

  defp owner_source(:space), do: "groups"
  defp owner_source(:project), do: "projects"
  defp owner_source(:goal), do: "goals"

  test "keeps default soft-delete filtering and handles missing associations" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_resource_hub(:hub, :space, :creator)
      |> Factory.add_folder(:folder, :hub)
      |> Factory.add_file(:deleted_file, :hub, folder: :folder)
      |> Factory.add_file(:deleted_node_file, :hub, folder: :folder)
      |> Factory.add_file(:deleted_folder_file, :hub, folder: :folder)
      |> Factory.add_file(:missing_hub_file, :hub)

    assert ResourceHubEmail.load_files([]) == []

    Repo.soft_delete!(ctx.deleted_file)
    deleted_node = Repo.get!(Operately.ResourceHubs.Node, ctx.deleted_node_file.node_id)
    Repo.soft_delete!(deleted_node)
    Repo.soft_delete!(ctx.folder)

    from(node in Operately.ResourceHubs.Node, where: node.id == ^ctx.missing_hub_file.node_id)
    |> Repo.update_all(set: [resource_hub_id: nil])

    files = ResourceHubEmail.load_files([ctx.deleted_file.id, ctx.deleted_node_file.id, ctx.deleted_folder_file.id, ctx.missing_hub_file.id])
    assert MapSet.new(Enum.map(files, & &1.id)) == MapSet.new([ctx.deleted_node_file.id, ctx.deleted_folder_file.id, ctx.missing_hub_file.id])

    assert %{node: nil, resource_hub: nil} = Enum.find(files, &(&1.id == ctx.deleted_node_file.id))
    assert %{node: %{resource_hub: nil}, resource_hub: nil} = Enum.find(files, &(&1.id == ctx.missing_hub_file.id))
    assert %{node: %{parent_folder: nil, resource_hub: %{id: hub_id}}, resource_hub: %{id: hub_id}} = Enum.find(files, &(&1.id == ctx.deleted_folder_file.id))
    assert hub_id == ctx.hub.id
  end
end
