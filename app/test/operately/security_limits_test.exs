defmodule Operately.SecurityLimitsTest do
  use Operately.DataCase, async: false

  alias Operately.{AccountRestrictions, SecurityLimits}
  alias Operately.SecurityLimits.Cache

  setup do
    previous = Cache.get()
    on_exit(fn -> :persistent_term.put(Cache, previous) end)
    :ok = Cache.refresh()
    %{limits: SecurityLimits.get!()}
  end

  test "the initial snapshot matches the site defaults", %{limits: limits} do
    assert Cache.get() == limits
    assert Map.take(limits, Map.keys(SecurityLimits.defaults())) == SecurityLimits.defaults()
  end

  test "saving all limits refreshes the local snapshot and notifies other instances", %{limits: limits} do
    :ok = OperatelyWeb.Endpoint.subscribe("security_limits")
    attrs = %{requests_per_ip: 600, requests_per_account: 150, distinct_failures: 20, admin_denials: 5, internal_network_blocks: 4}
    assert {:ok, saved} = SecurityLimits.update(limits.version, attrs)
    assert Map.take(saved, Map.keys(attrs)) == attrs
    assert Cache.get() == saved
    assert_receive %Phoenix.Socket.Broadcast{topic: "security_limits", event: "changed"}
    assert {:error, :changed} = SecurityLimits.update(limits.version, SecurityLimits.defaults())
    assert Cache.get() == saved
    assert SecurityLimits.get!() == saved
    refute_received %Phoenix.Socket.Broadcast{topic: "security_limits"}

    :ok = Supervisor.terminate_child(Operately.Supervisor, Cache)
    :persistent_term.erase(Cache)
    assert {:ok, _} = Supervisor.restart_child(Operately.Supervisor, Cache)
    assert Cache.get() == saved
  end

  test "invalid or incomplete edits leave the snapshot and database intact", %{limits: limits} do
    for {field, range} <- SecurityLimits.ranges(), value <- [range.first - 1, range.last + 1, 2.5, nil] do
      assert {:error, %Ecto.Changeset{} = changeset} = SecurityLimits.update(limits.version, Map.put(SecurityLimits.defaults(), field, value))
      assert errors_on(changeset)[field]
    end

    assert {:error, %Ecto.Changeset{}} = SecurityLimits.update(limits.version, %{admin_denials: 6})
    assert Cache.get() == limits
    assert SecurityLimits.get!() == limits
  end

  test "a rollback cannot publish uncommitted limits", %{limits: limits} do
    assert {:error, :rolled_back} =
             Repo.transaction(fn ->
               assert {:error, :in_transaction} = SecurityLimits.update(limits.version, %{SecurityLimits.defaults() | admin_denials: 5})
               Repo.rollback(:rolled_back)
             end)

    assert Cache.get() == limits
  end

  test "a notification reloads remote edits and a periodic check recovers a missed one", %{limits: limits} do
    Repo.update_all(SecurityLimits, set: [admin_denials: 7], inc: [version: 1])
    assert Cache.get() == limits
    OperatelyWeb.Endpoint.local_broadcast("security_limits", "changed", %{version: limits.version + 1})
    :sys.get_state(Cache)
    assert Cache.get().admin_denials == 7

    Repo.update_all(SecurityLimits, set: [admin_denials: 8], inc: [version: 1])
    send(Cache, :refresh)
    :sys.get_state(Cache)
    assert Cache.get().admin_denials == 8
  end

  @tag capture_log: true
  test "a failed refresh keeps the last valid snapshot", %{limits: limits} do
    Repo.delete_all(SecurityLimits)
    assert :error = Cache.refresh()
    assert Cache.get() == limits
  end

  test "changing a threshold preserves active windows and existing restrictions", %{limits: limits} do
    %{account: account} = Factory.add_account(%{}, :account)

    {_, queries} =
      Operately.Support.QueryCounter.count_selects(fn ->
        for _ <- 1..80, do: assert(:ok = AccountRestrictions.count_request(account))
      end)

    assert queries == %{}

    assert {:ok, saved} = SecurityLimits.update(limits.version, %{SecurityLimits.defaults() | requests_per_account: 60})
    refute AccountRestrictions.current(account)
    assert {:error, {:rate_limited, _}} = AccountRestrictions.count_request(account)
    assert Repo.get_by!(AccountRestrictions.Event, account_id: account.id).count == 81
    restriction = AccountRestrictions.current(account)
    assert {:ok, _} = SecurityLimits.update(saved.version, SecurityLimits.defaults())
    assert AccountRestrictions.current(account) == restriction
  end
end
