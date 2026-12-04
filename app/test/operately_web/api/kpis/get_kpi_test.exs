defmodule OperatelyWeb.Api.Kpis.GetKpiTest do
  use OperatelyWeb.TurboCase

  import Operately.KpisFixtures

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = query(ctx.conn, [:kpis, :get_kpi], %{})
    end
  end

  describe "get_kpi" do
    setup ctx do
      ctx =
        ctx
        |> Factory.setup()
        |> Factory.add_space(:space)
        |> Factory.add_space_member(:member, :space)
        |> Factory.add_space_member(:champion, :space)
        |> Factory.add_company_member(:outsider)

      kpi = kpi_fixture(ctx.creator, space_id: ctx.space.id, champion_id: ctx.champion.id)
      Map.put(ctx, :kpi, kpi)
    end

    test "a space member can get a KPI with its entries ordered by period for charting", ctx do
      description = %{"type" => "doc", "content" => [%{"type" => "paragraph", "content" => [%{"type" => "text", "text" => "Revenue retained each month"}]}]}
      {:ok, kpi} = Operately.Kpis.edit_kpi(ctx.creator, ctx.kpi, %{description: description})

      # Log entries out of order to prove the API returns them sorted.
      kpi_entry_fixture(ctx.member, kpi, value: 3.0, period: ~D[2026-03-01])
      kpi_entry_fixture(ctx.member, kpi, value: 1.0, period: ~D[2026-01-01])
      kpi_entry_fixture(ctx.member, kpi, value: 2.0, period: ~D[2026-02-01])

      ctx = Factory.log_in_person(ctx, :member)
      assert {200, res} = query(ctx.conn, [:kpis, :get_kpi], %{kpi_id: Paths.kpi_id(kpi)})

      assert res.kpi.id == Paths.kpi_id(kpi)
      assert Jason.decode!(res.kpi.description) == description
      periods = Enum.map(res.kpi.entries, & &1.period)
      assert periods == ["2026-01-01", "2026-02-01", "2026-03-01"]
      assert Enum.all?(res.kpi.entries, &(&1.comments_count == 0))
      assert res.kpi.annotations == []

      annotation = kpi_annotation_fixture(ctx.member, kpi, title: "Launched enterprise plan", date: ~D[2026-02-15])
      assert {200, res} = query(ctx.conn, [:kpis, :get_kpi], %{kpi_id: Paths.kpi_id(kpi)})
      assert [loaded] = res.kpi.annotations
      assert loaded.title == "Launched enterprise plan"
      assert loaded.date == "2026-02-15"
      assert loaded.id == Paths.kpi_annotation_id(annotation)
      assert res.kpi.subscription_list
      assert res.kpi.subscription_list.parent_type == "kpi"
    end

    test "lists visible measured goals with their own targets, visible parents, and closing readings", ctx do
      private = [company_access: 0, space_access: 0]
      target = [kpi_id: ctx.kpi.id, baseline_period: ~D[2026-11-01], from: 120, to: 144]
      kpi_entry_fixture(ctx.creator, ctx.kpi, value: 130, period: ~D[2026-12-01])

      ctx =
        ctx
        |> Factory.add_space(:planning)
        |> Factory.add_goal(:parent, :space)
        |> Factory.add_goal(:hidden_parent, :planning, private)
        |> Factory.add_goal(:growth, :space, name: "Growth", parent_goal: :parent)
        |> Factory.add_goal(:launch, :planning, name: "Launch", parent_goal: :hidden_parent)
        |> Factory.add_goal_target(:first, :growth, target)
        |> Factory.add_goal_target(:second, :growth, Keyword.merge(target, from: 125, to: 150))
        |> Factory.add_goal_target(:manual, :growth)
        |> Factory.add_goal_target(:third, :launch, target)
        |> Factory.add_goal_target(:hidden, :hidden_parent, target)
        |> Factory.close_goal(:launch)
        |> Factory.log_in_person(:member)

      kpi_entry_fixture(ctx.creator, ctx.kpi, value: 133, period: ~D[2026-12-07])
      assert {200, res} = query(ctx.conn, [:kpis, :get_kpi], %{kpi_id: Paths.kpi_id(ctx.kpi)})
      assert [growth, launch] = res.kpi.measured_goals
      assert growth.id == Paths.goal_id(ctx.growth)
      assert growth.parent_goal.id == Paths.goal_id(ctx.parent)
      assert Enum.sort(Enum.map(growth.targets, &{&1.from, &1.to, &1.value})) == [{120, 144, 133}, {125, 150, 133}]
      assert launch.id == Paths.goal_id(ctx.launch)
      assert launch.parent_goal == nil
      assert launch.closed_at
      assert [%{value: 130.0, reading_period: "2026-12-01", baseline_period: "2026-11-01"}] = launch.targets
    end

    test "a non-space-member cannot get a KPI", ctx do
      ctx = Factory.log_in_person(ctx, :outsider)
      assert {404, _} = query(ctx.conn, [:kpis, :get_kpi], %{kpi_id: Paths.kpi_id(ctx.kpi)})
    end
  end
end
