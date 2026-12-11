defmodule OperatelyWeb.Api.Documents.GetTest do
  use OperatelyWeb.TurboCase

  import Operately.GroupsFixtures
  import Operately.ResourceHubsFixtures

  alias Operately.Access.Binding

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = query(ctx.conn, [:documents, :get], %{})
    end
  end

  test "private documents reject an established member's retained session after removal", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_resource_hub(:hub, :space, :creator)
      |> Factory.add_document(:document, :hub, state: :published)
      |> Factory.add_space_member(:member, :space)
      |> Factory.preload(:member, :account)
      |> Factory.log_in_person(:member)

    ctx.member.account |> Ecto.Changeset.change(first_login_at: DateTime.utc_now() |> DateTime.truncate(:second)) |> Repo.update!()
    input = %{id: Paths.document_id(ctx.document)}
    assert {200, %{document: document}} = query(ctx.conn, [:documents, :get], input)
    assert document.id == input.id
    assert {:ok, _} = Operately.Operations.CompanyMemberRemoving.run(ctx.creator, Operately.Repo.reload(ctx.member))
    assert {404, response} = query(ctx.conn, [:documents, :get], input)
    refute Jason.encode!(response) =~ ctx.document.name
  end

  describe "permissions" do
    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.add_company_member(:person)
      |> Factory.log_in_person(:person)
    end

    @table [
      %{company: :no_access,      space: :no_access,      expected: 404},

      %{company: :no_access,      space: :view_access,    expected: 200},
      %{company: :no_access,      space: :comment_access, expected: 200},
      %{company: :no_access,      space: :edit_access,    expected: 200},
      %{company: :no_access,      space: :full_access,    expected: 200},

      %{company: :view_access,    space: :no_access,      expected: 200},
      %{company: :comment_access, space: :no_access,      expected: 200},
      %{company: :edit_access,    space: :no_access,      expected: 200},
      %{company: :full_access,    space: :no_access,      expected: 200},
    ]

    tabletest @table do
      test "if caller has levels company=#{@test.company} and space=#{@test.space}, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx, @test.company, @test.space)
        resource_hub = resource_hub_fixture(ctx.creator, space)
        doc = document_fixture(resource_hub.id, ctx.creator.id)

        assert {code, res} = query(ctx.conn, [:documents, :get], %{id: Paths.document_id(doc)})

        assert code == @test.expected

        case @test.expected do
          404 ->
            assert res.message == "The requested resource was not found"
          200 ->
            assert res.document.id == Paths.document_id(doc)
        end
      end
    end
  end

  describe "get_resource_hub_document functionality" do
    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.log_in_person(:creator)
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.add_goal(:goal, :space)
      |> Factory.add_resource_hub(:hub, :space, :creator)
      |> Factory.add_resource_hub(:project_hub, :project, :creator)
      |> Factory.add_resource_hub(:goal_hub, :goal, :creator)
      |> Factory.add_folder(:folder, :hub)
      |> Factory.add_document(:doc, :hub, folder: :folder)
      |> Factory.add_document(:project_doc, :project_hub)
      |> Factory.add_document(:goal_doc, :goal_hub)
    end

    test "get document", ctx do
      assert {200, res} = query(ctx.conn, [:documents, :get], %{id: Paths.document_id(ctx.doc)})

      assert res.document.id == Paths.document_id(ctx.doc)
    end

    test "public sharing URL is available only to editors requesting permissions", ctx do
      ctx.doc |> Ecto.Changeset.change(public_token: "shared") |> Repo.update!()
      input = %{id: Paths.document_id(ctx.doc), include_permissions: true}
      assert {200, %{document: %{public_url: url}}} = query(ctx.conn, [:documents, :get], input)
      assert is_binary(url)

      ctx = ctx |> Factory.add_space_member(:viewer, :space, permissions: :view_access) |> Factory.log_in_person(:viewer)
      assert {200, %{document: %{public_url: nil}}} = query(ctx.conn, [:documents, :get], input)
    end

    test "includes current_version", ctx do
      assert {200, res} =
               query(ctx.conn, [:documents, :get], %{
                 id: Paths.document_id(ctx.doc),
                 include_permissions: true
               })

      assert res.document.current_version == 1
      assert res.document.permissions.can_view == true
    end

    test "include_versions_count", ctx do
      assert {200, res} = query(ctx.conn, [:documents, :get], %{id: Paths.document_id(ctx.doc)})
      assert is_nil(res.document.versions_count)

      assert {200, res} =
               query(ctx.conn, [:documents, :get], %{
                 id: Paths.document_id(ctx.doc),
                 include_versions_count: true
               })

      assert res.document.versions_count == 1
    end

    test "include_author", ctx do
      assert {200, res} = query(ctx.conn, [:documents, :get], %{id: Paths.document_id(ctx.doc)})

      refute res.document.author

      assert {200, res} = query(ctx.conn, [:documents, :get], %{
        id: Paths.document_id(ctx.doc),
        include_author: true
      })

      assert res.document.author == Serializer.serialize(ctx.creator)
    end

    test "include_resource_hub", ctx do
      assert {200, res} = query(ctx.conn, [:documents, :get], %{id: Paths.document_id(ctx.doc)})

      refute res.document.resource_hub

      assert {200, res} = query(ctx.conn, [:documents, :get], %{
        id: Paths.document_id(ctx.doc),
        include_resource_hub: true,
      })

      assert res.document.resource_hub == Serializer.serialize(ctx.hub)
    end

    test "include_space", ctx do
      assert {200, res} = query(ctx.conn, [:documents, :get], %{id: Paths.document_id(ctx.doc)})

      refute res.document.space

      assert {200, res} = query(ctx.conn, [:documents, :get], %{
        id: Paths.document_id(ctx.doc),
        include_space: true,
      })

      assert res.document.space == Serializer.serialize(ctx.space, level: :essential)
    end

    test "include_parent_folder", ctx do
      assert {200, res} = query(ctx.conn, [:documents, :get], %{id: Paths.document_id(ctx.doc)})

      refute res.document.parent_folder

      assert {200, res} = query(ctx.conn, [:documents, :get], %{
        id: Paths.document_id(ctx.doc),
        include_parent_folder: true,
      })

      assert res.document.parent_folder == Repo.preload(ctx.folder, :node) |> Serializer.serialize()
    end

    test "include_potential_subscribers preserves included space", ctx do
      assert {200, res} = query(ctx.conn, [:documents, :get], %{
        id: Paths.document_id(ctx.doc),
        include_resource_hub: true,
        include_space: true,
        include_potential_subscribers: true,
      })

      assert res.document.resource_hub.id == Paths.resource_hub_id(ctx.hub)
      assert res.document.space == Serializer.serialize(ctx.space, level: :essential)
      assert length(res.document.potential_subscribers) == 1
    end

    test "include_potential_subscribers preserves parent_folder", ctx do
      assert {200, res} = query(ctx.conn, [:documents, :get], %{
        id: Paths.document_id(ctx.doc),
        include_parent_folder: true,
        include_potential_subscribers: true,
      })

      assert res.document.parent_folder == Repo.preload(ctx.folder, :node) |> Serializer.serialize()
      assert length(res.document.potential_subscribers) == 1
    end

    test "include_edit_subscribers includes implicit subscribers and excludes people who opted out", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:subscribed, :space)
        |> Factory.add_space_member(:canceled, :space)

      list = Repo.get!(Operately.Notifications.SubscriptionList, ctx.doc.subscription_list_id)
      assert {:ok, _} = Operately.Notifications.update_subscription_list(list, %{send_to_everyone: true})

      assert {:ok, _} =
               Operately.Notifications.create_subscription(%{
                 subscription_list_id: list.id,
                 person_id: ctx.canceled.id,
                 type: :invited,
                 canceled: true
               })

      assert {200, %{document: document}} =
               query(ctx.conn, [:documents, :get], %{id: Paths.document_id(ctx.doc), include_edit_subscribers: true})

      assert MapSet.new(document.edit_subscribers, & &1.person.id) == MapSet.new([Paths.person_id(ctx.creator), Paths.person_id(ctx.subscribed)])
    end

    test "include_project returns the project-backed hub parent", ctx do
      assert {200, res} =
               query(ctx.conn, [:documents, :get], %{
                 id: Paths.document_id(ctx.project_doc),
                 include_project: true
               })

      refute res.document.resource_hub
      assert res.document.project.id == Paths.project_id(ctx.project)
      assert res.document.project.space.id == Paths.space_id(ctx.space)
    end

    test "include_resource_hub and include_project keep the project-backed hub data", ctx do
      assert {200, res} =
               query(ctx.conn, [:documents, :get], %{
                 id: Paths.document_id(ctx.project_doc),
                 include_resource_hub: true,
                 include_project: true
               })

      assert res.document.resource_hub.id == Paths.resource_hub_id(ctx.project_hub)
      assert res.document.project.id == Paths.project_id(ctx.project)
      assert res.document.project.space.id == Paths.space_id(ctx.space)
    end

    test "include_goal returns the goal-backed hub data", ctx do
      assert {200, res} =
               query(ctx.conn, [:documents, :get], %{
                 id: Paths.document_id(ctx.goal_doc),
                 include_goal: true
               })

      refute res.document.resource_hub
      assert res.document.goal.id == Paths.goal_id(ctx.goal)
      assert res.document.goal.space.id == Paths.space_id(ctx.space)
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
end
