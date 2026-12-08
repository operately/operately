defmodule OperatelyWeb.Api.Links.DeleteTest do
  use OperatelyWeb.TurboCase

  alias Operately.ResourceHubs.Link
  alias Operately.Access.Binding

  import Operately.GroupsFixtures
  import Operately.ResourceHubsFixtures

  setup ctx do
    ctx |> Factory.setup()
  end

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:links, :delete], %{})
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
        link = link_fixture(resource_hub, ctx.creator)

        assert {code, res} = mutation(ctx.conn, [:links, :delete], %{
          link_id: Paths.link_id(link),
        })
        assert code == @test.expected

        case @test.expected do
          200 ->
            {:error, :not_found} = Link.get(:system, id: link.id)
          403 ->
            {:ok, _} = Link.get(:system, id: link.id)
            assert res.message == "You don't have permission to perform this action"
          404 ->
            {:ok, _} = Link.get(:system, id: link.id)
            assert res.message == "The requested resource was not found"
        end
      end
    end
  end

  describe "functionality" do
    setup ctx do
      ctx
      |> Factory.add_space(:space)
      |> Factory.log_in_person(:creator)
      |> Factory.add_resource_hub(:hub, :space, :creator)
      |> Factory.add_link(:link, :hub)
    end

    test "the feed keeps the deletion activity with the last link name", ctx do
      assert {200, _} = mutation(ctx.conn, [:links, :update], %{
        link_id: Paths.link_id(ctx.link), name: "Team handbook", type: "other", url: ctx.link.url
      })

      assert {200, res} = mutation(ctx.conn, [:links, :delete], %{
        link_id: Paths.link_id(ctx.link),
      })

      assert res.success

      refute Repo.get(Link, ctx.link.id, with_deleted: true)

      assert {200, %{activities: [activity]}} = query(ctx.conn, [:companies, :list_activities], %{
        scope_type: :company,
        scope_id: Paths.company_id(ctx.company),
        actions: ["resource_hub_link_deleted", "resource_hub_link_edited"]
      })

      assert activity.action == "resource_hub_link_deleted"
      assert activity.content.link_name == "Team handbook"
      assert activity.content.link == nil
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
