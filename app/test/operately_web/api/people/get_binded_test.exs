defmodule OperatelyWeb.Api.People.GetBindedTest do
  use OperatelyWeb.TurboCase

  alias Operately.Support.Factory
  alias Operately.Access.Binding

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_company_member(:silvia)
    |> Factory.add_space(:product_space)
    |> Factory.add_space_member(:mike, :product_space)
    |> Factory.add_space_member(:jane, :product_space)
    |> Factory.add_project(:hello, :product_space)
    |> Factory.add_goal(:goal, :product_space, company_access: Binding.no_access())
    |> Factory.add_project_contributor(:champion, :hello)
  end

  test "no access to not logged in users", ctx do
    assert {401, _} = query(ctx.conn, [:people, :get_binded], %{
      resourse_type: "project",
      resourse_id: Paths.project_id(ctx.hello)
    })
  end

  test "rejects unsupported resource types on both APIs", ctx do
    ctx = ctx |> Factory.log_in_person(:mike) |> Factory.add_api_token(:token, :mike)
    inputs = %{resourse_type: "unknown", resourse_id: Paths.project_id(ctx.hello)}

    assert {400, _} = query(ctx.conn, [:people, :get_binded], inputs)
    assert {400, _} = external_query(ctx.conn, ctx.token, "people/get_binded", inputs)
  end

  test "a missing resource of a supported type returns not found", ctx do
    ctx = Factory.log_in_person(ctx, :mike)
    assert {404, _} = query(ctx.conn, [:people, :get_binded], %{resourse_type: "project", resourse_id: Ecto.UUID.generate()})
  end

  test "loads people with access to a space", ctx do
    ctx = Factory.log_in_person(ctx, :mike)
    inputs = %{resourse_type: "space", resourse_id: Paths.space_id(ctx.product_space)}

    assert {200, result} = query(ctx.conn, [:people, :get_binded], inputs)
    assert Enum.any?(result.people, &(&1.id == Paths.person_id(ctx.mike)))
  end

  test "loading binded people for a project", ctx do
    ctx = log_in_account(ctx, ctx.mike)

    assert {200, result} = query(ctx.conn, [:people, :get_binded], %{
      resourse_type: "project",
      resourse_id: Paths.project_id(ctx.hello)
    })

    assert length(result.people) == 5
    assert_includes_person result.people, ctx.mike.id, :edit_access
    assert_includes_person result.people, ctx.jane.id, :edit_access
    assert_includes_person result.people, ctx.silvia.id, :edit_access
    assert_includes_person result.people, ctx.creator.id, :full_access
    assert_includes_person result.people, ctx.champion.person_id, :edit_access
  end

  test "loading binded people for a goal", ctx do
    ctx = log_in_account(ctx, ctx.mike)

    assert {200, result} = query(ctx.conn, [:people, :get_binded], %{
      resourse_type: "goal",
      resourse_id: Paths.goal_id(ctx.goal)
    })

    assert length(result.people) == 3
    assert_includes_person result.people, ctx.mike.id, :comment_access
    assert_includes_person result.people, ctx.jane.id, :comment_access
    assert_includes_person result.people, ctx.creator.id, :full_access
  end

  test "when user is not binded to the project it should return not found", ctx do
    ctx = Factory.edit_project_company_members_access(ctx, :hello, :no_access)
    ctx = log_in_account(ctx, ctx.silvia)

    assert {404, _} = query(ctx.conn, [:people, :get_binded], %{
      resourse_type: "project",
      resourse_id: Paths.project_id(ctx.hello)
    })
  end

  defp assert_includes_person(people, person_id, access_level) do
    person = Operately.People.get_person!(person_id)
    returned_person = Enum.find(people, fn p -> p.id == Paths.person_id(person) end)

    assert returned_person != nil
    assert returned_person.access_level == Operately.Access.Binding.from_atom(access_level)
  end
end
