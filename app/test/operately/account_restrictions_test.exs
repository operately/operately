defmodule Operately.AccountRestrictionsTest do
  use Operately.DataCase

  alias Ecto.Adapters.SQL.Sandbox
  alias Operately.AccountRestrictions
  alias Operately.AccountRestrictions.{Event, Incident}
  alias Operately.People.Account

  @now ~U[2026-12-21 22:00:00.000000Z]

  describe "automatic decisions" do
    setup ctx, do: Factory.add_account(ctx, :account)

    test "an escalation replaces the deadline and weaker signals cannot move it", %{account: account} do
      assert {:ok, first} = record(account, :high_volume, 0)
      assert first.action == :throttled
      assert first.expires_at == at(300)

      assert {:ok, stronger} = record(account, :distinct_failures, 20)
      assert stronger.incident_id == first.incident_id
      assert stronger.action == :restricted
      assert stronger.expires_at == at(3620)

      assert {:ok, weaker} = record(account, :high_volume, 60)
      assert weaker.action == :restricted
      assert weaker.expires_at == stronger.expires_at
      assert AccountRestrictions.current(account, at(3619)).action == :restricted
      assert AccountRestrictions.current(account, at(3620)) == nil
      assert Repo.reload!(first).action == :throttled
    end

    test "a retry after expiry cannot reopen the incident or create a new one", %{account: account} do
      key = Ecto.UUID.generate()
      assert {:ok, event} = record(account, :high_volume, 0, key)
      assert {:ok, :duplicate} = record(account, :high_volume, 3700, key)
      assert AccountRestrictions.current(account, at(3700)) == nil
      assert [%{count: 301, kind: :high_volume}] = Repo.all(from e in Event, where: e.account_id == ^account.id)
      assert Repo.get!(Incident, event.incident_id).account_id == account.id

      assert {:ok, next} = record(account, :high_volume, 3700)
      assert next.incident_id != event.incident_id
      assert next.expires_at == at(4000)
    end

    test "only distinct qualifying signals in the same hour suspend for review", %{account: account} do
      assert {:ok, _} = record(account, :admin_denied, 0)
      assert {:ok, _} = record(account, :admin_denied, 60)
      assert AccountRestrictions.current(account, at(60)) == nil

      assert {:ok, timed} = record(account, :internal_network_blocked, 3600)
      assert timed.action == :suspended
      assert timed.expires_at == at(3600 + 86_400)
      assert {:ok, review} = record(account, :admin_denied, 3610)
      assert review.action == :pending_review
      assert review.expires_at == nil
      assert AccountRestrictions.current(account, at(100_000)).action == :pending_review
    end

    test "an early restore starts a fresh internal network block count", ctx do
      ctx = Factory.add_account(ctx, :admin)
      {:ok, admin} = Account.promote_to_admin(ctx.admin)
      account = ctx.account

      assert :ok = AccountRestrictions.count_internal_network_block(account)
      assert {:ok, first} = AccountRestrictions.count_internal_network_block(account)
      assert first.action == :suspended

      snapshot = AccountRestrictions.restore_snapshot(account)
      assert {:ok, _} = AccountRestrictions.review(account, {:restore, snapshot}, admin, "Resolved")

      assert :ok = AccountRestrictions.count_internal_network_block(account)
      refute AccountRestrictions.current(account)
      assert {:ok, second} = AccountRestrictions.count_internal_network_block(account)
      assert second.action == :suspended
      refute second.incident_id == first.incident_id
    end

    test "overlapping suspensions from separate incidents expire independently", %{account: account} do
      {:ok, first} = record(account, :internal_network_blocked, 0)
      {:ok, second} = record(account, :internal_network_blocked, 3600)

      assert first.incident_id != second.incident_id
      assert AccountRestrictions.current(account, at(86_400)).id == second.incident_id
      assert AccountRestrictions.current(account, at(90_000)) == nil
    end
  end

  describe "administrator decisions" do
    setup ctx do
      ctx = ctx |> Factory.add_account(:account) |> Factory.add_account(:admin)
      {:ok, admin} = Account.promote_to_admin(ctx.admin)
      %{ctx | admin: admin}
    end

    test "requires a site administrator, a reason and an incident belonging to the target", ctx do
      assert {:error, :forbidden} = AccountRestrictions.review(ctx.account, :suspend, ctx.account, "Investigation")
      assert {:error, :reason_required} = AccountRestrictions.review(ctx.account, :suspend, ctx.admin, " ")
      {:ok, event} = record(ctx.account, :admin_denied, 0)
      assert {:error, :not_found} = AccountRestrictions.review(ctx.admin, {:confirm, event.incident_id}, ctx.admin, "Wrong account")
      assert Repo.aggregate(from(e in Event, where: e.account_id in ^[ctx.account.id, ctx.admin.id]), :count) == 1
    end

    test "confirming a second distinct incident bans the account and preserves the audit history", ctx do
      {:ok, first} = record(ctx.account, :admin_denied, 0)
      {:ok, second} = record(ctx.account, :admin_denied, 3600)
      assert {:ok, _} = review(ctx, {:confirm, first.incident_id}, 3700)
      assert {:error, :already_reviewed} = review(ctx, {:confirm, first.incident_id}, 3710)
      assert AccountRestrictions.current(ctx.account, at(3710)) == nil
      assert {:ok, ban} = review(ctx, {:confirm, second.incident_id}, 3720)
      assert ban.action == :banned
      assert ban.actor_id == ctx.admin.id
      assert ban.reason == "Investigation"
      assert ban.occurred_at == at(3720)
      assert AccountRestrictions.current(ctx.account, at(100_000)).action == :banned
      restriction = AccountRestrictions.restore_snapshot(ctx.account, at(100_001))
      assert {:ok, _} = review(ctx, {:restore, restriction}, 100_001)
      assert AccountRestrictions.current(ctx.account, at(100_001)) == nil
      assert Repo.reload!(ban).action == :banned
    end

    test "dismissing an automatic incident preserves an independent manual suspension", ctx do
      {:ok, automatic} = record(ctx.account, :distinct_failures, 0)
      assert {:ok, _} = review(ctx, :suspend, 10)
      assert {:ok, _} = review(ctx, {:dismiss, automatic.incident_id}, 20)
      assert AccountRestrictions.current(ctx.account, at(20)).action == :pending_review
      restriction = AccountRestrictions.restore_snapshot(ctx.account, at(30))
      assert {:ok, _} = review(ctx, {:restore, restriction}, 30)
      assert AccountRestrictions.current(ctx.account, at(30)) == nil
    end

    test "repeating a manual suspension cannot create two confirmable incidents", ctx do
      assert {:ok, event} = review(ctx, :suspend, 0)
      assert {:error, :already_suspended} = review(ctx, :suspend, 1)
      assert {:ok, _} = review(ctx, {:dismiss, event.incident_id}, 2)
      assert AccountRestrictions.current(ctx.account, at(2)) == nil
    end

    test "a manual suspension to investigate a flag does not count as a second offense", ctx do
      {:ok, flag} = record(ctx.account, :admin_denied, 0)
      {:ok, manual} = review(ctx, :suspend, 1)
      assert {:ok, _} = review(ctx, {:confirm, flag.incident_id}, 2)
      assert {:error, :manual_suspension} = review(ctx, {:confirm, manual.incident_id}, 3)
      assert AccountRestrictions.current(ctx.account, at(4)).action == :pending_review
    end

    test "a stale restore cannot lift a ban imposed on the same incident", ctx do
      {:ok, first} = record(ctx.account, :admin_denied, 0)
      {:ok, _} = review(ctx, {:confirm, first.incident_id}, 1)
      {:ok, second} = record(ctx.account, :distinct_failures, 3600)
      restriction = AccountRestrictions.restore_snapshot(ctx.account, at(3601))
      assert {:ok, _} = review(ctx, {:confirm, second.incident_id}, 3602)
      assert {:error, :restriction_changed} = review(ctx, {:restore, restriction}, 3603)
      assert AccountRestrictions.current(ctx.account, at(3604)).action == :banned
    end

    test "a stale restore cannot clear a second ban with the same severity and expiry", ctx do
      {:ok, first} = record(ctx.account, :admin_denied, 0)
      {:ok, second} = record(ctx.account, :admin_denied, 3600)
      {:ok, third} = record(ctx.account, :admin_denied, 7200)
      {:ok, _} = review(ctx, {:confirm, first.incident_id}, 7201)
      {:ok, _} = review(ctx, {:confirm, second.incident_id}, 7202)
      snapshot = AccountRestrictions.restore_snapshot(ctx.account, at(7203))
      {:ok, _} = review(ctx, {:confirm, third.incident_id}, 7204)

      assert {:error, :restriction_changed} = review(ctx, {:restore, snapshot}, 7205)
      assert AccountRestrictions.current(ctx.account, at(7205)).action == :banned
      fresh = AccountRestrictions.restore_snapshot(ctx.account, at(7206))
      assert {:ok, _} = review(ctx, {:restore, fresh}, 7207)
      assert AccountRestrictions.current(ctx.account, at(7207)) == nil
    end

    test "new signals after confirmation open a reviewable incident within the hour", ctx do
      {:ok, flag} = record(ctx.account, :admin_denied, 0)
      {:ok, _} = review(ctx, {:confirm, flag.incident_id}, 1)
      {:ok, next} = record(ctx.account, :distinct_failures, 2)

      assert next.incident_id != flag.incident_id
      assert next.action == :restricted
      assert {:ok, _} = review(ctx, {:dismiss, next.incident_id}, 3)
      assert AccountRestrictions.current(ctx.account, at(4)) == nil
    end
  end

  test "suspending the only owner leaves the account, memberships and ownership intact", ctx do
    ctx = Factory.setup(ctx)
    assert {:ok, _} = record(ctx.account, :internal_network_blocked, 0)
    assert AccountRestrictions.current(ctx.account, at(1)).action == :suspended
    assert Repo.reload!(ctx.account).email == ctx.account.email
    assert Operately.People.Person.active?(Repo.reload!(ctx.creator))
    assert Enum.map(Operately.Companies.list_owners(ctx.company), & &1.id) == [ctx.creator.id]
  end

  test "competing signals serialize into one incident and the stronger decision wins" do
    Sandbox.unboxed_run(Repo, fn ->
      %{account: account} = Factory.add_account(%{}, :account)
      parent = self()

      try do
        first =
          Task.async(fn ->
            Sandbox.unboxed_run(Repo, fn ->
              Repo.transaction(fn ->
                {:ok, event} = record(account, :distinct_failures, 0)
                send(parent, {:recorded, event})

                receive do
                  :commit -> :ok
                after
                  5_000 -> raise "Transaction was not released"
                end
              end)
            end)
          end)

        assert_receive {:recorded, event}, 5_000
        second = Task.async(fn -> Sandbox.unboxed_run(Repo, fn -> record(account, :high_volume, 1) end) end)
        assert Task.yield(second, 50) == nil
        send(first.pid, :commit)
        assert {:ok, :ok} = Task.await(first)
        assert {:ok, other} = Task.await(second)
        assert other.incident_id == event.incident_id
        assert AccountRestrictions.current(account, at(2)).action == :restricted
      after
        Repo.delete_all(from e in Event, where: e.account_id == ^account.id)
        Repo.delete_all(from i in Incident, where: i.account_id == ^account.id)
        Repo.delete!(account)
      end
    end)
  end

  defp record(account, kind, seconds, key \\ Ecto.UUID.generate()) do
    count = %{high_volume: 301, distinct_failures: 50, admin_denied: 3, internal_network_blocked: 2}
    AccountRestrictions.record(account, kind, key, Map.fetch!(count, kind), now: at(seconds))
  end

  defp review(ctx, action, seconds) do
    AccountRestrictions.review(ctx.account, action, ctx.admin, "Investigation", now: at(seconds))
  end

  defp at(seconds), do: DateTime.add(@now, seconds, :second)
end
