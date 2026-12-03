defmodule OperatelyWeb.Api.Goals.CreateTargetTest do
  use OperatelyWeb.TurboCase
  import Operately.KpisFixtures

  alias Operately.Access.Binding
  alias Operately.Goals.Target

  setup ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:planning)
      |> Factory.add_space(:metrics, company_permissions: Binding.no_access())
      |> Factory.add_space_member(:editor, :metrics, permissions: :view_access)
      |> Factory.add_goal(:goal, :planning, targets: [], champion: :editor)
      |> Factory.log_in_person(:editor)

    kpi = kpi_fixture(ctx.creator, space_id: ctx.metrics.id, unit: "teams")
    entry = kpi_entry_fixture(ctx.creator, kpi, value: 120, period: ~D[2026-10-05])
    inputs = %{goal_id: Paths.goal_id(ctx.goal), name: "Grow teams", kpi_id: Paths.kpi_id(kpi), baseline_entry_id: Paths.kpi_entry_id(entry), percentage_change: 20}
    Map.merge(ctx, %{kpi: kpi, inputs: inputs})
  end

  test "a goal editor can select a historical reading from a KPI they can view", ctx do
    kpi_entry_fixture(ctx.creator, ctx.kpi, value: 128, period: ~D[2026-11-16])
    assert {200, %{target_id: id}} = mutation(ctx.conn, [:goals, :create_target], ctx.inputs)
    assert %{from: 120.0, to: 144.0, unit: "teams", baseline_period: ~D[2026-10-05], kpi_id: kpi_id} = Repo.get!(Target, id)
    assert kpi_id == ctx.kpi.id
  end

  test "the same KPI measures independent goals, and deleting one target preserves the other", ctx do
    ctx = ctx |> Factory.add_goal(:other, :planning, targets: [], champion: :editor) |> Factory.add_api_token(:token, :editor, read_only: false)
    assert {200, %{target_id: first}} = external_mutation(Phoenix.ConnTest.build_conn(), ctx.token, "goals/create_target", ctx.inputs)
    inputs = %{ctx.inputs | goal_id: Paths.goal_id(ctx.other), percentage_change: 10}
    assert {200, %{target_id: second}} = mutation(ctx.conn, [:goals, :create_target], inputs)
    assert {404, _} = mutation(ctx.conn, [:goals, :delete_target], %{goal_id: inputs.goal_id, target_id: Paths.target_id(first)})
    assert {200, _} = mutation(ctx.conn, [:goals, :delete_target], %{goal_id: ctx.inputs.goal_id, target_id: Paths.target_id(first)})
    assert %{to: 132.0, kpi_id: kpi_id} = Repo.get!(Target, second)
    assert kpi_id == ctx.kpi.id
  end

  test "goal readers only receive baselines from KPI spaces they can view", ctx do
    assert {200, _} = mutation(ctx.conn, [:goals, :create_target], ctx.inputs)
    inputs = %{id: ctx.inputs.goal_id, include_markdown: true}
    assert {200, %{goal: %{targets: [%{baseline_period: "2026-10-05", kpi_id: id}]}}} = query(ctx.conn, [:goals, :get], inputs)
    assert id == Paths.kpi_id(ctx.kpi.id)
    reader = ctx |> Factory.add_company_member(:reader) |> Factory.log_in_person(:reader)
    assert {200, %{goal: %{targets: []}, markdown: markdown}} = query(reader.conn, [:goals, :get], inputs)
    refute markdown =~ ctx.inputs.name

    feed = %{scope_type: "goal", scope_id: ctx.inputs.goal_id, actions: ["goal_target_adding"]}
    assert {200, %{activities: [activity]}} = query(reader.conn, [:companies, :list_activities], feed)
    refute activity.content[:target_name]
  end

  test "read-only billing blocks measured target writes", ctx do
    %{company_id: ctx.company.id, access_state: :read_only}
    |> Operately.Billing.CompanyBillingAccount.changeset()
    |> Repo.insert!()

    assert {403, _} = mutation(ctx.conn, [:goals, :create_target], ctx.inputs)
  end

  test "rejects unrelated readings, client-supplied baselines and ambiguous or unchanged objectives", ctx do
    other = kpi_fixture(ctx.creator, space_id: ctx.metrics.id)
    entry = kpi_entry_fixture(ctx.creator, other)
    assert {404, _} = mutation(ctx.conn, [:goals, :create_target], %{ctx.inputs | baseline_entry_id: Paths.kpi_entry_id(entry)})

    for invalid <- [%{start_value: 120}, %{unit: "teams"}, %{target_value: 144}, %{percentage_change: 0}] do
      assert {400, _} = mutation(ctx.conn, [:goals, :create_target], Map.merge(ctx.inputs, invalid))
    end

    zero = kpi_entry_fixture(ctx.creator, ctx.kpi, value: 0, period: ~D[2026-11-01])
    inputs = %{ctx.inputs | baseline_entry_id: Paths.kpi_entry_id(zero)}
    assert {400, _} = mutation(ctx.conn, [:goals, :create_target], inputs)
    assert {200, _} = mutation(ctx.conn, [:goals, :create_target], inputs |> Map.delete(:percentage_change) |> Map.put(:target_value, 5))
  end

  test "requires both goal edit and same-company KPI view access", ctx do
    ctx = Factory.add_company_member(ctx, :reader)
    reader = Factory.log_in_person(ctx, :reader)
    assert {403, _} = mutation(reader.conn, [:goals, :create_target], ctx.inputs)

    ctx = Factory.add_goal(ctx, :reader_goal, :planning, champion: :reader)
    assert {404, _} = mutation(reader.conn, [:goals, :create_target], %{ctx.inputs | goal_id: Paths.goal_id(ctx.reader_goal)})

    other = %{} |> Factory.setup() |> Factory.add_space(:space)
    kpi = kpi_fixture(other.creator, space_id: other.space.id)
    entry = kpi_entry_fixture(other.creator, kpi)
    assert {404, _} = mutation(ctx.conn, [:goals, :create_target], %{ctx.inputs | kpi_id: Paths.kpi_id(kpi), baseline_entry_id: Paths.kpi_entry_id(entry)})
  end
end
