defmodule OperatelyWeb.Api.ResourceHubs.CopyFolderTest do
  use OperatelyWeb.TurboCase

  import Ecto.Query, only: [from: 2]

  alias Operately.ResourceHubs
  alias Operately.ResourceHubs.Node
  alias Operately.Access.Binding

  import Operately.GroupsFixtures
  import Operately.ResourceHubsFixtures

  setup ctx do
    ctx |> Factory.setup()
  end

  describe "destination folder authorization" do
    setup ctx do
      ctx
      |> Factory.add_company_member(:actor)
      |> Factory.add_space(:source_space, company_permissions: Binding.edit_access())
      |> Factory.fetch_default_resource_hub(:hub, :source_space)
      |> Factory.add_folder(:folder, :hub)
      |> Factory.add_blob(:blob, :actor)
      |> Factory.log_in_person(:actor)
    end

    for destination <- [:foreign, :inaccessible, :accessible_other_hub, :missing] do
      @destination destination

      test "rejects #{@destination} destination before writes", ctx do
        destination_id =
          case @destination do
            :foreign ->
              foreign = %{} |> Factory.setup() |> Factory.add_space(:space) |> Factory.fetch_default_resource_hub(:hub, :space) |> Factory.add_folder(:folder, :hub)
              foreign.folder.id

            :missing ->
              Ecto.UUID.generate()

            scope ->
              access = if scope == :inaccessible, do: Binding.no_access(), else: Binding.edit_access()

              other =
                ctx |> Factory.add_space(:other_space, company_permissions: access) |> Factory.fetch_default_resource_hub(:other_hub, :other_space) |> Factory.add_folder(:other_folder, :other_hub)

              other.other_folder.id
          end

        nodes = Repo.all(Operately.ResourceHubs.Node)
        activities = Repo.aggregate(Operately.Activities.Activity, :count)
        subscriptions = Repo.aggregate(Operately.Notifications.SubscriptionList, :count)

        ctx = Factory.add_api_token(ctx, :destination_token, :actor, read_only: false)
        assert {404, _} = mutation(ctx.conn, [:resource_hubs, :copy_folder], %{folder_id: ctx.folder.id, dest_parent_folder_id: destination_id})
        assert {404, _} = external_mutation(ctx.conn, ctx.destination_token, "resource_hubs/copy_folder", %{folder_id: ctx.folder.id, dest_parent_folder_id: destination_id})

        assert Repo.all(Operately.ResourceHubs.Node) == nodes
        assert Repo.aggregate(Operately.Activities.Activity, :count) == activities
        assert Repo.aggregate(Operately.Notifications.SubscriptionList, :count) == subscriptions
        assert Repo.reload(ctx.blob).status == :pending
      end
    end
  end

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:resource_hubs, :copy_folder], %{})
    end
  end

  describe "permissions" do
    @table [
      %{company: :no_access,      space: :no_access,      expected: 404},

      %{company: :no_access,      space: :comment_access, expected: 403},
      %{company: :no_access,      space: :edit_access,    expected: 200},
      %{company: :no_access,      space: :full_access,    expected: 200},

      %{company: :comment_access, space: :no_access,      expected: 403},
      %{company: :edit_access,    space: :no_access,      expected: 200},
      %{company: :full_access,    space: :no_access,      expected: 200},
    ]

    setup ctx do
      ctx
      |> Factory.add_company_member(:person)
      |> Factory.log_in_person(:person)
    end

    tabletest @table do
      test "if caller has levels company=#{@test.company} and space=#{@test.space}, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx, @test.company, @test.space)
        resource_hub = resource_hub_fixture(ctx.creator, space)
        folder = folder_fixture(resource_hub.id)

        assert {code, res} = mutation(ctx.conn, [:resource_hubs, :copy_folder], %{
          folder_id: Paths.folder_id(folder),
        })
        assert code == @test.expected

        case @test.expected do
          200 ->
            assert res.folder_id
            assert ResourceHubs.count_children(resource_hub) == 2
          403 ->
            assert ResourceHubs.count_children(resource_hub) == 1
            assert res.message == "You don't have permission to perform this action"
          404 ->
            assert ResourceHubs.count_children(resource_hub) == 1
            assert res.message == "The requested resource was not found"
        end
      end
    end
  end

  test "ordinary editor copies a shared folder without another author's draft", ctx do
    ctx =
      ctx
      |> Factory.add_space(:shared_space)
      |> Factory.add_space_member(:editor, :shared_space)
      |> Factory.fetch_default_resource_hub(:hub, :shared_space)
      |> Factory.add_folder(:folder, :hub)
      |> Factory.add_document(:published, :hub, folder: :folder, name: "Shared guide")
      |> Factory.add_document(:private_draft, :hub, folder: :folder, state: :draft, name: "Private notes")
      |> Factory.log_in_person(:editor)

    assert {200, %{folder_id: copied_folder_id}} = mutation(ctx.conn, [:resource_hubs, :copy_folder], %{folder_id: Paths.folder_id(ctx.folder)})

    copied_folder = fetch_folder(copied_folder_id)
    assert [%{id: copied_document_id, name: "Shared guide", state: :published}] = ResourceHubs.list_documents(copied_folder)
    assert copied_document_id != ctx.published.id
    assert ResourceHubs.count_children(copied_folder) == 1

    source_nodes = from(n in Node, where: n.parent_folder_id == ^ctx.folder.id)
    author_nodes = source_nodes |> Node.preload_content(ctx.creator) |> Repo.all()
    editor_nodes = source_nodes |> Node.preload_content(ctx.editor) |> Repo.all()

    assert Enum.any?(author_nodes, &(&1.document && &1.document.id == ctx.private_draft.id))
    refute Enum.any?(editor_nodes, &(&1.document && &1.document.id == ctx.private_draft.id))
    assert Repo.reload!(ctx.private_draft).state == :draft
  end

  describe "functionality" do
    setup ctx do
      ctx
      |> Factory.log_in_person(:creator)
      |> Factory.add_space(:space)
      |> Factory.add_resource_hub(:hub, :space, :creator)
      |> Factory.add_folder(:folder, :hub)
      |> Factory.add_document(:doc, :hub, folder: :folder)
      |> Factory.add_file(:file1, :hub, folder: :folder)
      |> Factory.add_link(:link, :hub, folder: :folder)
      |> Factory.preload(:folder, :node)
      |> Factory.preload(:doc, :node)
      |> Factory.preload(:file1, :node)
      |> Factory.preload(:link, :node)
    end

    test "creates a copy of folder", ctx do
      assert ResourceHubs.count_children(ctx.hub) == 4
      assert ResourceHubs.count_children(ctx.folder) == 3

      assert {200, res} = mutation(ctx.conn, [:resource_hubs, :copy_folder], %{
        folder_id: Paths.folder_id(ctx.folder),
      })

      assert ResourceHubs.count_children(ctx.hub) == 8
      assert ResourceHubs.count_children(ctx.folder) == 3

      assert_folder_copied(ctx, res.folder_id)
    end

    test "copies folder into another parent folder", ctx do
      ctx = Factory.add_folder(ctx, :parent_folder, :hub)

      assert ResourceHubs.count_children(ctx.hub) == 5
      assert ResourceHubs.count_children(ctx.parent_folder) == 0
      assert ResourceHubs.count_children(ctx.folder) == 3

      assert {200, res} = mutation(ctx.conn, [:resource_hubs, :copy_folder], %{
        folder_id: Paths.folder_id(ctx.folder),
        dest_parent_folder_id: Paths.folder_id(ctx.parent_folder),
      })

      assert ResourceHubs.count_children(ctx.hub) == 9
      assert ResourceHubs.count_children(ctx.parent_folder) == 1
      assert ResourceHubs.count_children(ctx.folder) == 3

      assert_folder_copied(ctx, res.folder_id)

      assert ctx.folder.node.parent_folder_id == nil

      new_folder = fetch_folder(res.folder_id)
      assert new_folder.node.parent_folder_id == ctx.parent_folder.id
    end

    test "folder is copied and copy has a different name", ctx do
      assert ResourceHubs.count_children(ctx.hub) == 4
      assert ResourceHubs.count_children(ctx.folder) == 3

      assert {200, res} = mutation(ctx.conn, [:resource_hubs, :copy_folder], %{
        folder_name: "Brand new name",
        folder_id: Paths.folder_id(ctx.folder),
      })

      assert ResourceHubs.count_children(ctx.hub) == 8
      assert ResourceHubs.count_children(ctx.folder) == 3

      assert_folder_copied(ctx, res.folder_id)

      new_folder = fetch_folder(res.folder_id)

      refute ctx.folder.name == new_folder.name
      assert new_folder.name == "Brand new name"
      assert new_folder.node.name == nil
    end

    test "folder is copied and copy has the same name", ctx do
      assert ResourceHubs.count_children(ctx.hub) == 4
      assert ResourceHubs.count_children(ctx.folder) == 3

      assert {200, res} = mutation(ctx.conn, [:resource_hubs, :copy_folder], %{
        folder_id: Paths.folder_id(ctx.folder),
      })

      assert ResourceHubs.count_children(ctx.hub) == 8
      assert ResourceHubs.count_children(ctx.folder) == 3

      assert_folder_copied(ctx, res.folder_id)

      new_folder = fetch_folder(res.folder_id)
      assert ctx.folder.name == new_folder.name
      assert new_folder.node.name == nil
    end
  end

  #
  # Steps
  #

  defp fetch_folder(short_id) do
    {:ok, id} = OperatelyWeb.Api.Helpers.decode_id(short_id)
    {:ok, folder} = ResourceHubs.Folder.get(:system, id: id, opts: [preload: :node])
    folder
  end

  defp assert_folder_copied(ctx, new_folder_id) do
    new_folder = fetch_folder(new_folder_id)

    assert ResourceHubs.count_children(new_folder) == 3

    new_document = ResourceHubs.list_documents(new_folder) |> hd()
    assert_document_created(ctx.doc, new_document)

    new_link = ResourceHubs.list_links(new_folder) |> hd()
    assert_link_created(ctx.link, new_link)

    new_file = ResourceHubs.list_files(new_folder) |> hd()
    assert_file_created(ctx.file1, new_file)
  end

  defp assert_document_created(document, new_document) do
    refute document.node.id == new_document.node.id
    assert document.name == new_document.name
    assert new_document.node.type == :document

    refute document.id == new_document.id
    assert document.content == new_document.content
  end

  defp assert_link_created(link, new_link) do
    refute link.node.id == new_link.node.id
    assert link.name == new_link.name
    assert new_link.node.name == nil
    assert new_link.node.type == :link

    refute link.id == new_link.id
    assert link.url == new_link.url
    assert link.type == new_link.type
    assert link.description == new_link.description
  end

  defp assert_file_created(file, new_file) do
    refute file.node.id == new_file.node.id
    assert file.name == new_file.name
    assert new_file.node.name == nil
    assert new_file.node.type == :file

    refute file.id == new_file.id
    assert file.description == new_file.description
  end

  #
  # Helpers
  #

  defp create_space(ctx, company_members_level, space_members_level) do
    space = group_fixture(ctx.creator, %{company_id: ctx.company.id, company_permissions: Binding.from_atom(company_members_level)})

    if space_members_level != :no_access do
      {:ok, _} = Operately.Groups.add_members(ctx.creator, space.id, [%{
        id: ctx.person.id,
        access_level: Binding.from_atom(space_members_level)
      }])
    end

    space
  end
end
