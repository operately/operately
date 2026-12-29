defmodule OperatelyWeb.Api.CompanyTransfers.ListExportRunsTest do
  use OperatelyWeb.TurboCase

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = query(ctx.conn, [:company_transfers, :list_export_runs], %{})
    end
  end

  describe "permissions" do
    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.add_company_member(:member)
      |> Factory.add_company_member(:owner)
    end

    test "company member cannot list export runs", ctx do
      ctx = Factory.log_in_person(ctx, :member)

      assert {403, res} = query(ctx.conn, [:company_transfers, :list_export_runs], %{})

      assert res.message == "You don't have permission to perform this action"
    end

    test "company owner can list export runs", ctx do
      Operately.Companies.add_owner(ctx.creator, ctx.owner.id)
      ctx = Factory.log_in_person(ctx, :owner)

      assert {200, res} = query(ctx.conn, [:company_transfers, :list_export_runs], %{})

      assert res.export_runs == []
    end
  end

  describe "list_export_runs functionality" do
    setup ctx do
      ctx
      |> Factory.setup()
      |> Factory.add_company_member(:owner)
      |> Factory.preload(:owner, :account)
      |> Factory.log_in_person(:owner)
    end

    test "returns empty list when no exports exist", ctx do
      Operately.Companies.add_owner(ctx.creator, ctx.owner.id)

      assert {200, res} = query(ctx.conn, [:company_transfers, :list_export_runs], %{})

      assert res.export_runs == []
    end

    test "returns completed and pending export runs for the company", ctx do
      Operately.Companies.add_owner(ctx.creator, ctx.owner.id)

      now = DateTime.utc_now()
      attrs = %{status: :completed, started_at: DateTime.add(now, -60, :second), completed_at: now, percentage: 100.0}
      {:ok, completed} = Operately.CompanyTransfers.create_export_run(ctx.company, ctx.owner.account, attrs, dispatch: false)
      {:ok, pending} = Operately.CompanyTransfers.create_export_run(ctx.company, ctx.owner.account, %{}, dispatch: false)

      assert {200, res} = query(ctx.conn, [:company_transfers, :list_export_runs], %{})

      assert length(res.export_runs) == 2
      ids = Enum.map(res.export_runs, & &1.id)
      assert completed.id in ids
      assert pending.id in ids
    end

    test "does not return export runs from other companies", ctx do
      Operately.Companies.add_owner(ctx.creator, ctx.owner.id)

      {:ok, run} = Operately.CompanyTransfers.create_export_run(ctx.company, ctx.owner.account, %{}, dispatch: false)

      other_ctx =
        Factory.setup(%{})
        |> Factory.add_company_member(:owner)
        |> Factory.preload(:owner, :account)

      {:ok, _} = Operately.CompanyTransfers.create_export_run(other_ctx.company, other_ctx.owner.account, %{}, dispatch: false)

      assert {200, res} = query(ctx.conn, [:company_transfers, :list_export_runs], %{})

      assert Enum.map(res.export_runs, & &1.id) == [run.id]
    end

    test "sanitizes failed export error messages", ctx do
      Operately.Companies.add_owner(ctx.creator, ctx.owner.id)

      {:ok, run} =
        Operately.CompanyTransfers.create_export_run(
          ctx.company,
          ctx.owner.account,
          %{status: :failed, error_message: "No ownership path to company for table projects"},
          dispatch: false
        )

      assert {200, res} = query(ctx.conn, [:company_transfers, :list_export_runs], %{})

      failed_run = Enum.find(res.export_runs, &(&1.id == run.id))

      assert failed_run.error_message ==
               "We couldn't create the export package. Please try again. If it keeps failing, contact support."
    end
  end
end
