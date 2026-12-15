defmodule OperatelyWeb.Api.Documents.CreateTest do
  import Ecto.Query, only: [from: 2]
  use OperatelyWeb.TurboCase

  alias Operately.ResourceHubs
  alias Operately.Access.Binding
  alias Operately.Support.RichText
  alias Operately.Notifications.SubscriptionList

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

    test "web and external requests cannot claim another member's file or copy a private draft", ctx do
      ctx =
        ctx
        |> Factory.add_blob(:other)
        |> Factory.add_document(:draft, :hub, state: :draft)
        |> Factory.add_api_token(:token, :actor, read_only: false)

      {:ok, blob} = Operately.Blobs.finalize_upload(ctx.other)
      node = %{"type" => "blob", "attrs" => %{"id" => Paths.blob_id(blob), "src" => Operately.Blobs.Blob.url(blob)}}
      inputs = %{resource_hub_id: ctx.hub.id, name: "Document", content: Jason.encode!(%{"type" => "doc", "content" => [node]})}

      assert {404, _} = mutation(ctx.conn, [:documents, :create], inputs)
      assert {404, _} = external_mutation(ctx.conn, ctx.token, "documents/create", inputs)
      assert {404, _} = mutation(ctx.conn, [:documents, :create], Map.merge(inputs, %{content: "{}", copied_document_id: ctx.draft.id}))
      assert Repo.reload!(blob).attachment_state == :fresh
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
        assert {404, _} = mutation(ctx.conn, [:documents, :create], %{resource_hub_id: ctx.hub.id, folder_id: destination_id, name: "Document", content: "{}"})
        assert {404, _} = external_mutation(ctx.conn, ctx.destination_token, "documents/create", %{resource_hub_id: ctx.hub.id, folder_id: destination_id, name: "Document", content: "{}"})

        assert Repo.all(Operately.ResourceHubs.Node) == nodes
        assert Repo.aggregate(Operately.Activities.Activity, :count) == activities
        assert Repo.aggregate(Operately.Notifications.SubscriptionList, :count) == subscriptions
        assert Repo.reload(ctx.blob).status == :pending
      end
    end
  end

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:documents, :create], %{})
    end
  end

  test "copies of publicly shared documents start private", ctx do
    ctx =
      ctx
      |> Factory.add_space(:space)
      |> Factory.add_resource_hub(:hub, :space, :creator)
      |> Factory.add_document(:original, :hub)
      |> Factory.log_in_person(:creator)

    ctx.original |> Ecto.Changeset.change(public_token: "original-link") |> Repo.update!()

    assert {200, result} = mutation(ctx.conn, [:documents, :create], %{
      resource_hub_id: Paths.resource_hub_id(ctx.hub),
      copied_document_id: Paths.document_id(ctx.original),
      name: "Private copy",
      content: Jason.encode!(ctx.original.content)
    })

    {:ok, id} = OperatelyWeb.Api.Helpers.decode_id(result.document.id)
    {:ok, copy} = ResourceHubs.Document.get(:system, id: id)
    assert copy.public_token == nil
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

        assert {code, res} = mutation(ctx.conn, [:documents, :create], %{
          resource_hub_id: Paths.resource_hub_id(resource_hub),
          name: "My document",
          content: RichText.rich_text("content", :as_string)
        })
        assert code == @test.expected

        case @test.expected do
          200 ->
            documents = ResourceHubs.list_documents(resource_hub)
            assert res.document.id == Paths.document_id(hd(documents))
          403 ->
            assert ResourceHubs.list_documents(resource_hub) == []
            assert res.message == "You don't have permission to perform this action"
          404 ->
            assert ResourceHubs.list_documents(resource_hub) == []
            assert res.message == "The requested resource was not found"
        end
      end
    end
  end

  describe "functionality" do
    setup ctx do
      ctx
      |> Factory.add_space(:space)
      |> Factory.add_space_member(:person, :space)
      |> Factory.log_in_person(:person)
      |> Factory.fetch_default_resource_hub(:hub, :space)
    end

    test "creates document within hub", ctx do
      assert ResourceHubs.list_documents(ctx.hub) == []

      assert {200, res} = mutation(ctx.conn, [:documents, :create], %{
        resource_hub_id: Paths.resource_hub_id(ctx.hub),
        name: "My document",
        content: RichText.rich_text("content", :as_string)
      })

      documents = ResourceHubs.list_documents(ctx.hub)

      assert length(documents) == 1
      assert res.document.id == Paths.document_id(hd(documents))
      assert res.document.state == "published"
      assert get_activity(res)
    end

    test "creates document within folder", ctx do
      ctx = Factory.add_folder(ctx, :folder, :hub)

      assert ResourceHubs.list_documents(ctx.folder) == []

      assert {200, res} = mutation(ctx.conn, [:documents, :create], %{
        resource_hub_id: Paths.resource_hub_id(ctx.hub),
        folder_id: Paths.folder_id(ctx.folder),
        name: "My document",
        content: RichText.rich_text("content", :as_string)
      })

      documents = ResourceHubs.list_documents(ctx.folder)

      assert length(documents) == 1
      assert res.document.id == Paths.document_id(hd(documents))
    end

    test "creates draft document", ctx do
      assert ResourceHubs.list_documents(ctx.hub) == []

      assert {200, res} = mutation(ctx.conn, [:documents, :create], %{
        resource_hub_id: Paths.resource_hub_id(ctx.hub),
        name: "My document",
        content: RichText.rich_text("content", :as_string),
        post_as_draft: true,
      })

      assert res.document.state == "draft"
      refute get_activity(res)
    end

    test "requires resource_hub_id", ctx do
      assert {400, _} =
               mutation(ctx.conn, [:documents, :create], %{
                 name: "My document",
                 content: RichText.rich_text("content", :as_string),
               })
    end
  end

  describe "subscriptions to notifications" do
    setup ctx do
      ctx
      |> Factory.add_space(:space)
      |> Factory.add_space_member(:p1, :space)
      |> Factory.add_space_member(:p2, :space)
      |> Factory.add_space_member(:p3, :space)
      |> Factory.log_in_person(:creator)
      |> Factory.add_resource_hub(:hub, :space, :creator)
    end

    test "creates subscription list for document", ctx do
      people = [ctx.p1, ctx.p2, ctx.p3]

      assert {200, res} = mutation(ctx.conn, [:documents, :create], %{
        resource_hub_id: Paths.resource_hub_id(ctx.hub),
        name: "My document",
        content: RichText.rich_text("content", :as_string),
        send_notifications_to_everyone: true,
        subscriber_ids: Enum.map(people, &(Paths.person_id(&1))),
      })

      {:ok, id} = OperatelyWeb.Api.Helpers.decode_id(res.document.id)
      {:ok, list} = SubscriptionList.get(:system, parent_id: id, opts: [preload: :subscriptions])

      assert list.send_to_everyone
      assert length(list.subscriptions) == 4

      Enum.each([ctx.creator | people], fn p ->
        assert Enum.filter(list.subscriptions, &(&1.person_id == p.id))
      end)
    end

    test "adds mentioned people to subscription list", ctx do
      people = [ctx.p1, ctx.p2, ctx.p3]
      content = RichText.rich_text(mentioned_people: people)

      assert {200, res} = mutation(ctx.conn, [:documents, :create], %{
        resource_hub_id: Paths.resource_hub_id(ctx.hub),
        name: "My document",
        content: content,
        send_notifications_to_everyone: false,
        subscriber_ids: [],
      })

      {:ok, id} = OperatelyWeb.Api.Helpers.decode_id(res.document.id)
      {:ok, list} = SubscriptionList.get(:system, parent_id: id, opts: [preload: :subscriptions])

      assert length(list.subscriptions) == 4

      Enum.each([ctx.creator | people], fn p ->
        assert Enum.filter(list.subscriptions, &(&1.person_id == p.id))
      end)
    end

    test "doesn't create repeated subscription", ctx do
      people = [ctx.creator, ctx.p1, ctx.p2, ctx.p3]
      content = RichText.rich_text(mentioned_people: people)

      assert {200, res} = mutation(ctx.conn, [:documents, :create], %{
        resource_hub_id: Paths.resource_hub_id(ctx.hub),
        name: "My document",
        content: content,
        send_notifications_to_everyone: false,
        subscriber_ids: Enum.map(people, &(Paths.person_id(&1))),
      })

      {:ok, id} = OperatelyWeb.Api.Helpers.decode_id(res.document.id)
      {:ok, list} = SubscriptionList.get(:system, parent_id: id, opts: [preload: :subscriptions])

      assert length(list.subscriptions) == 4

      Enum.each(people, fn p ->
        assert Enum.filter(list.subscriptions, &(&1.person_id == p.id))
      end)
    end

    test "uses defaults for omitted optional inputs", ctx do
      assert {200, res} = mutation(ctx.conn, [:documents, :create], %{
        resource_hub_id: Paths.resource_hub_id(ctx.hub),
        name: "My document",
        content: RichText.rich_text("content", :as_string),
      })

      {:ok, id} = OperatelyWeb.Api.Helpers.decode_id(res.document.id)
      {:ok, list} = SubscriptionList.get(:system, parent_id: id, opts: [preload: :subscriptions])

      assert res.document.state == "published"
      refute list.send_to_everyone
      assert length(list.subscriptions) == 1
      assert hd(list.subscriptions).person_id == ctx.creator.id
    end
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

  defp get_activity(res) do
    {:ok, id} = OperatelyWeb.Api.Helpers.decode_id(res.document.id)

    from(a in Operately.Activities.Activity,
      where: a.action == "resource_hub_document_created" and a.content["document_id"] == ^id
    )
    |> Repo.one()
  end
end
