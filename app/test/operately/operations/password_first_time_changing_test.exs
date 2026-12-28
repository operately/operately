defmodule Operately.Operations.PasswordFirstTimeChangingTest do
  use Operately.DataCase

  import Operately.CompaniesFixtures
  import Operately.PeopleFixtures
  import Operately.InviteLinksFixtures

  alias Operately.People.Account
  alias Operately.Activities.Activity

  setup :setup_invitation

  # A sandboxed company can hold the same unique short ID as an unboxed insert.
  defp setup_invitation(%{unboxed: true}), do: :ok

  defp setup_invitation(_ctx) do
    company = company_fixture()
    inviter = person_fixture_with_account(%{company_id: company.id})
    member = person_fixture_with_account(%{company_id: company.id, has_open_invitation: true})
    invite_link = personal_invite_link_fixture(%{company_id: company.id, author_id: inviter.id, person_id: member.id})

    attrs = %{
      password: "AaBb12345@#cC",
      password_confirmation: "AaBb12345@#cC",
    }

    {:ok, company: company, member: member, invite_link: invite_link, attrs: attrs}
  end

  test "PasswordFirstTimeChanging operation changes password", ctx do
    member_account = Repo.preload(ctx.member, :account).account
    refute Account.valid_password?(member_account, ctx.attrs.password)

    {:ok, _} = Operately.Operations.PasswordFirstTimeChanging.run(ctx.attrs, ctx.invite_link)

    member_account = Repo.reload(member_account)
    assert Account.valid_password?(member_account, ctx.attrs.password)
  end

  test "PasswordFirstTimeChanging operation marks first login", ctx do
    member_account = Repo.preload(ctx.member, :account).account
    assert is_nil(member_account.first_login_at)

    {:ok, _} = Operately.Operations.PasswordFirstTimeChanging.run(ctx.attrs, ctx.invite_link)

    member_account = Repo.get!(Account, member_account.id)
    assert member_account.first_login_at
  end

  test "PasswordFirstTimeChanging operation creates activity", ctx do
    {:ok, _} = Operately.Operations.PasswordFirstTimeChanging.run(ctx.attrs, ctx.invite_link)

    activity = from(a in Activity, where: a.action == "password_first_time_changed" and a.content["member_email"] == ^ctx.member.email) |> Repo.one()

    assert activity.content["company_id"] == ctx.company.id
    assert activity.content["invite_link_id"] == ctx.invite_link.id
  end

  test "PasswordFirstTimeChanging operation creates joined activity", ctx do
    {:ok, _} = Operately.Operations.PasswordFirstTimeChanging.run(ctx.attrs, ctx.invite_link)

    activity = from(a in Activity, where: a.action == "company_member_joined" and a.author_id == ^ctx.member.id) |> Repo.one()

    assert activity.content["company_id"] == ctx.company.id
    assert activity.content["person_id"] == ctx.member.id
  end
  test "rejects an established account even with stale preloaded data", ctx do
    link = Repo.preload(ctx.invite_link, person: [:account])
    account = link.person.account
    established = account |> Ecto.Changeset.change(first_login_at: ~U[2026-01-01 00:00:00Z]) |> Repo.update!()

    assert {:error, :provisioning, :invalid_invitation, _} = Operately.Operations.PasswordFirstTimeChanging.run(ctx.attrs, link)
    assert Repo.reload!(account).hashed_password == established.hashed_password
    assert Repo.reload!(account).first_login_at == established.first_login_at
    assert Repo.reload!(link).is_active
  end

  test "rejects the previous token after an invitation is refreshed", ctx do
    {:ok, refreshed} = Operately.InviteLinks.refresh_personal_invite_link(ctx.invite_link)
    assert {:error, :provisioning, :invalid_invitation, _} = Operately.Operations.PasswordFirstTimeChanging.run(ctx.attrs, ctx.invite_link)
    assert Repo.reload!(refreshed).is_active
    assert {:ok, _} = Operately.Operations.PasswordFirstTimeChanging.run(ctx.attrs, refreshed)
  end

  test "revalidates current invitation type, state, expiration and account association", ctx do
    for changes <- [%{is_active: false}, %{expires_at: ~U[2020-01-01 00:00:00Z]}, %{type: :company_wide}, %{person_id: nil}] do
      link = personal_invite_link_fixture(%{company_id: ctx.company.id, author_id: ctx.invite_link.author_id, person_id: ctx.member.id})
      {:ok, _} = Operately.InviteLinks.update_invite_link(link, changes)
      assert {:error, :provisioning, :invalid_invitation, _} = Operately.Operations.PasswordFirstTimeChanging.run(ctx.attrs, link)
    end

    assert Repo.preload(ctx.member, :account).account.first_login_at == nil
  end

  test "rejects an invitation reassigned to a different account after preloading", ctx do
    link = Repo.preload(ctx.invite_link, person: [:account])
    other = Factory.setup(%{}) |> Factory.add_company_member(:member)
    {:ok, _} = Operately.InviteLinks.update_invite_link(link, %{person_id: other.member.id})
    assert {:error, :provisioning, :invalid_invitation, _} = Operately.Operations.PasswordFirstTimeChanging.run(ctx.attrs, link)
    assert Repo.reload!(link.person.account).first_login_at == nil
    assert Repo.preload(other.member, :account).account.first_login_at == nil
  end

  test "a refreshed link cannot authorize inputs carrying its old token", ctx do
    {:ok, refreshed} = Operately.InviteLinks.refresh_personal_invite_link(ctx.invite_link)

    for attrs <- [
          Map.put(ctx.attrs, :token, ctx.invite_link.token),
          %{"password" => ctx.attrs.password, "token" => ctx.invite_link.token},
          Map.put(ctx.attrs, :token, nil)
        ] do
      assert {:error, :provisioning, :invalid_invitation, _} = Operately.Operations.PasswordFirstTimeChanging.run(attrs, refreshed)
    end

    assert Repo.reload!(refreshed).is_active
  end

  test "invalid password rolls back onboarding", ctx do
    account = Repo.preload(ctx.member, :account).account
    count = Repo.aggregate(Activity, :count)
    assert {:error, :member_account, %Ecto.Changeset{}, _} = Operately.Operations.PasswordFirstTimeChanging.run(%{password: "short"}, ctx.invite_link)
    assert Repo.reload!(account).hashed_password == account.hashed_password
    assert Repo.reload!(account).first_login_at == nil
    assert Repo.reload!(ctx.invite_link).is_active
    assert Repo.aggregate(Activity, :count) == count
  end

  test "successful onboarding revokes all personal links across companies and rejects replay", ctx do
    other = Factory.setup(%{})
    account = Repo.preload(ctx.member, :account).account
    other = other |> Map.put(:invited_account, account) |> Factory.add_company_member(:member, account: :invited_account)
    link = personal_invite_link_fixture(%{company_id: other.company.id, author_id: other.creator.id, person_id: other.member.id})
    unrelated = personal_invite_link_fixture(%{company_id: other.company.id, author_id: other.creator.id})
    {:ok, company_wide} = Operately.InviteLinks.create_invite_link(%{company_id: other.company.id, author_id: other.creator.id})

    assert {:ok, _} = Operately.Operations.PasswordFirstTimeChanging.run(ctx.attrs, link)
    refute Repo.reload!(link).is_active
    refute Repo.reload!(ctx.invite_link).is_active
    assert Repo.reload!(unrelated).is_active
    assert Repo.reload!(company_wide).is_active
    committed = Repo.reload!(account)
    count = Repo.aggregate(Activity, :count)

    for retained <- [link, ctx.invite_link] do
      assert {:error, :provisioning, :invalid_invitation, _} = Operately.Operations.PasswordFirstTimeChanging.run(%{password: "Replacement123!"}, retained)
    end

    assert Repo.reload!(account).hashed_password == committed.hashed_password
    assert Repo.reload!(account).first_login_at == committed.first_login_at
    assert Repo.aggregate(Activity, :count) == count
    assert Repo.get(Operately.People.Person, ctx.member.id)
    assert Repo.get(Operately.People.Person, other.member.id)
  end

  @tag :unboxed
  test "competing invitations wait on the account and only one completion commits" do
    alias Ecto.Adapters.SQL.Sandbox
    alias Operately.Operations.PasswordFirstTimeChanging

    Sandbox.unboxed_run(Repo, fn ->
      {:ok, invites} = Repo.transaction(&personal_invites_across_companies_fixture/0)
      parent = self()

      try do
        first =
          Task.async(fn ->
            Sandbox.unboxed_run(Repo, fn ->
              Repo.transaction(fn ->
                assert {:ok, _} = PasswordFirstTimeChanging.run(%{password: "WinnerPassword123!"}, invites.invitation_b)
                send(parent, {:provisioned, self()})

                receive do
                  :commit -> :ok
                after
                  5_000 -> raise "completion was not released"
                end
              end)
            end)
          end)

        assert_receive {:provisioned, winner}, 5_000

        second =
          Task.async(fn ->
            Sandbox.unboxed_run(Repo, fn ->
              %{rows: [[backend_pid]]} = Repo.query!("SELECT pg_backend_pid()")
              send(parent, {:competing, backend_pid})
              PasswordFirstTimeChanging.run(%{password: "LoserPassword123!"}, invites.invitation_a)
            end)
          end)

        assert_receive {:competing, backend_pid}, 5_000
        assert_waiting_on_lock(backend_pid)
        assert Task.yield(second, 0) == nil
        send(winner, :commit)
        assert {:ok, :ok} = Task.await(first)
        assert {:error, :provisioning, :invalid_invitation, _} = Task.await(second)
        account = Repo.reload!(invites.account)
        assert Account.valid_password?(account, "WinnerPassword123!")
        refute Account.valid_password?(account, "LoserPassword123!")
        assert account.first_login_at
        refute Repo.reload!(invites.invitation_a).is_active
        refute Repo.reload!(invites.invitation_b).is_active
        member_ids = [invites.member_a.id, invites.member_b.id]
        assert Repo.aggregate(from(a in Activity, where: a.author_id in ^member_ids and a.action == "password_first_time_changed"), :count) == 1
        assert Repo.aggregate(from(a in Activity, where: a.author_id in ^member_ids and a.action == "company_member_joined"), :count) == 1
      after
        Enum.each(invites.companies, &Repo.delete!/1)
        Enum.each([invites.account | invites.owners], &Repo.delete!/1)
      end
    end)
  end

  defp assert_waiting_on_lock(backend_pid, attempts \\ 100) do
    %{rows: [[blocked]]} = Repo.query!("SELECT cardinality(pg_blocking_pids($1)) > 0", [backend_pid])

    if blocked or attempts == 0 do
      assert blocked, "competing completion did not wait for a database lock"
    else
      Process.sleep(10)
      assert_waiting_on_lock(backend_pid, attempts - 1)
    end
  end
end
