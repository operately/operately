defmodule Operately.InviteLinks.InvitationVerificationTest do
  use Operately.DataCase
  import Mock

  alias Operately.InviteLinks.{InvitationCode, InvitationVerification, PersonalInvitation}
  alias Operately.People.{Account, EmailActivationCode}
  alias Operately.SystemSettings
  alias OperatelyEmail.Mailers.BaseMailer

  @email "alice@example.com"
  @password "StrongPassword123!"

  setup :setup_invitation

  defp setup_invitation(%{unboxed: true}), do: :ok

  defp setup_invitation(ctx) do
    on_exit(fn -> SystemSettings.Cache.clear() end)
    ctx = Factory.setup(ctx)
    Map.put(ctx, :link, invite(ctx))
  end

  test "only a code delivered to the invited address confirms a new account with public signup disabled", %{link: link} do
    set_config(:allow_signup_with_email, false)
    assert {:error, :code_required} = verify(link, {:password, @password, nil})
    code = send_code(link)
    assert {:error, :not_found} = EmailActivationCode.consume(@email, code)
    assert {:ok, account} = verify(link, {:password, @password, code})
    assert account.email == @email
    assert account.confirmed_at
    assert Account.valid_password?(account, @password)
    refute Repo.exists?(from c in InvitationCode, where: c.invite_link_id == ^link.id and not is_nil(c.code_hash))
  end

  test "manual setup is only available without delivery and leaves email unconfirmed", %{link: link} do
    with_mock BaseMailer, [:passthrough], email_delivery_configured?: fn -> false end do
      assert {:error, :delivery_unavailable} = InvitationVerification.send_code(link)
      assert {:ok, account} = verify(link, {:password, @password, nil})
      assert is_nil(account.confirmed_at)
      assert Account.valid_password?(account, @password)
    end
  end

  test "a saved provider prevents manual setup even when delivery is unavailable", %{link: link} do
    SystemSettings.Cache.refresh()
    {:ok, _} = SystemSettings.upsert(%{email_config: %{provider: :smtp}})

    with_mock BaseMailer, [:passthrough], email_delivery_configured?: fn -> false end do
      assert {:error, :delivery_unavailable} = verify(link, {:password, @password, nil})
    end
  end

  test "unreadable mail settings cannot authorize manual setup", %{link: link} do
    with_mocks [
      {BaseMailer, [:passthrough], email_delivery_configured?: fn -> false end},
      {SystemSettings, [:passthrough], get: fn -> raise "settings unavailable" end}
    ] do
      assert {:error, :delivery_unavailable} = verify(link, {:password, @password, nil})
      refute Operately.People.get_account_by_email(@email)
    end
  end

  test "mail failure permits retry without enabling manual setup", %{link: link} do
    with_mock BaseMailer, [:passthrough], deliver_now: fn _ -> {:error, :smtp} end do
      assert {:error, :delivery_failed} = InvitationVerification.send_code(link)
      assert {:error, :code_required} = verify(link, {:password, @password, nil})
    end

    assert :ok = InvitationVerification.send_code(link)
  end

  test "code attempts persist across failed verifications and stop after five", %{link: link} do
    code = send_code(link)

    for _ <- 1..4 do
      assert {:error, :invalid_code} = verify(link, {:password, @password, "wrong"})
    end

    assert {:error, :too_many_attempts} = verify(link, {:password, @password, "wrong"})
    assert {:error, :too_many_attempts} = verify(link, {:password, @password, code})
  end

  test "expired codes and expired invitations are rejected", %{link: link} do
    code = send_code(link)
    past = DateTime.add(DateTime.utc_now(:second), -1)
    Repo.update_all(from(c in InvitationCode, where: c.invite_link_id == ^link.id), set: [expires_at: past])
    assert {:error, :code_expired} = verify(link, {:password, @password, code})
    Repo.update!(change(link, expires_at: past))
    assert {:error, :invite_link_expired} = InvitationVerification.send_code(link)
  end

  test "another company, a renewed token and a canceled invitation cannot use the code", %{link: link} do
    other = invite(Factory.setup(%{}))
    code = send_code(link)
    assert {:error, :invalid_code} = verify(other, {:password, @password, code})
    assert {:error, :rate_limited} = InvitationVerification.send_code(other)
    {:ok, renewed} = PersonalInvitation.resend(link)
    assert {:error, :not_pending} = verify(link, {:password, @password, code})
    assert {:error, :invalid_code} = verify(renewed, {:password, @password, code})
    {:ok, _} = PersonalInvitation.cancel(renewed)
    assert {:error, :not_pending} = verify(renewed, {:password, @password, code})
    assert {:error, :rate_limited} = InvitationVerification.send_code(other)
  end

  test "a replacement supersedes the previous code and hourly delivery is capped", %{link: link} do
    first = send_code(link)
    assert {:error, :rate_limited} = InvitationVerification.send_code(link)
    age_sends(link)
    send_code(link)
    assert {:error, :invalid_code} = verify(link, {:password, @password, first})

    for _ <- 3..10 do
      age_sends(link)
      send_code(link)
    end

    age_sends(link)
    assert {:error, :rate_limited} = InvitationVerification.send_code(link)
  end

  test "invalid passwords leave the code usable", %{link: link} do
    code = send_code(link)
    assert {:error, %Ecto.Changeset{}} = verify(link, {:password, "short", code})
    assert {:ok, _} = verify(link, {:password, @password, code})
  end

  test "an unsuccessful join rolls back account creation and code consumption", %{link: link} do
    proof = {:password, @password, send_code(link)}
    assert {:error, :join_failed} = InvitationVerification.with_identity(link, proof, fn _, _, _ -> {:error, :join_failed} end)
    refute Operately.People.get_account_by_email(@email)
    assert {:ok, _} = verify(link, proof)
  end

  test "an account created after issuance requires sign-in even before first login", ctx do
    code = send_code(ctx.link)
    account = Operately.PeopleFixtures.account_fixture(%{email: @email})
    assert is_nil(account.first_login_at)
    assert {:error, :sign_in_required} = verify(ctx.link, {:password, @password, code})
    assert {:error, :sign_in_required} = InvitationVerification.send_code(ctx.link)
    assert {:error, :wrong_account} = verify(ctx.link, {:signed_in, ctx.account})

    with_mock BaseMailer, [:passthrough], email_delivery_configured?: fn -> false end do
      assert {:error, :sign_in_required} = verify(ctx.link, {:password, @password, nil})
    end

    assert {:ok, existing} = verify(ctx.link, {:signed_in, account})
    assert existing.hashed_password == account.hashed_password
    assert existing.confirmed_at == account.confirmed_at
  end

  test "the account lookup must match the address on the locked invitation", ctx do
    stale = %{ctx.link | invited_email: ctx.account.email}
    assert {:error, :not_pending} = verify(stale, {:signed_in, ctx.account})
  end

  test "a revoked session cannot authorize a join", ctx do
    account = Operately.PeopleFixtures.account_fixture(%{email: @email})
    Repo.update!(change(account, credential_version: Ecto.UUID.generate()))
    assert {:error, :wrong_account} = verify(ctx.link, {:signed_in, account})
  end

  test "a replacement account cannot claim the original recipient's invitation", ctx do
    original = Operately.PeopleFixtures.account_fixture(%{email: "other@example.com"})
    link = invite(ctx, original.email)
    Repo.update!(change(original, email: "moved@example.com"))
    replacement = Operately.PeopleFixtures.account_fixture(%{email: original.email})
    assert {:error, :recipient_changed} = verify(link, {:signed_in, replacement})
  end

  test "Google accepts the same long invited addresses as password signup", ctx do
    set_config(:allow_login_with_google, true)
    email = "alice@" <> String.duplicate("long-subdomain.", 11) <> "example.com"
    assert {:ok, account} = verify(invite(ctx, email), {:google, google_auth(email, true)})
    assert account.email == email
  end

  test "Google sign-in respects the login setting and preserves existing credentials", %{link: link} do
    account = Operately.PeopleFixtures.account_fixture(%{email: @email})
    proof = {:google, google_auth(@email, true)}
    set_config(:allow_login_with_google, false)
    assert {:error, :invalid_identity} = verify(link, proof)
    Application.put_env(:operately, :allow_login_with_google, true)
    assert {:ok, confirmed} = verify(link, proof)
    assert confirmed.confirmed_at
    assert confirmed.hashed_password == account.hashed_password
  end

  test "only trusted Google sign-in for the matching verified address confirms the account", %{link: link} do
    set_config(:allow_signup_with_google, false)
    set_config(:allow_login_with_google, true)
    auth = google_auth(@email, true)
    assert {:error, :invalid_identity} = verify(link, {:google, google_auth(@email, false)})
    assert {:error, :invalid_identity} = verify(link, {:google, google_auth("other@example.com", true)})
    assert {:error, :invalid_identity} = verify(link, {:google, %{auth | provider: :other}})
    assert {:ok, account} = verify(link, {:google, google_auth("ALICE@example.com", true)})
    assert account.confirmed_at
    assert account.email == @email
  end

  @tag :unboxed
  test "a code request waits for the account without holding the invitation and rechecks the token" do
    alias Ecto.Adapters.SQL.Sandbox

    Sandbox.unboxed_run(Repo, fn ->
      ctx = Factory.setup(%{}) |> Factory.add_account(:recipient)
      parent = self()

      try do
        link = invite(ctx, ctx.recipient.email)

        {:ok, request} =
          Repo.transact(fn ->
            {:ok, _} = Repo.Locking.lock_for_update(Repo, ctx.recipient)

            request =
              Task.async(fn ->
                Sandbox.unboxed_run(Repo, fn ->
                  %{rows: [[pid]]} = Repo.query!("SELECT pg_backend_pid()")
                  send(parent, {:requesting, pid})
                  InvitationVerification.send_code(link)
                end)
              end)

            assert_receive {:requesting, pid}, 5_000
            assert_waiting_on_account(pid, 100)
            # The account holder must still be able to acquire the invitation lock.
            Repo.query!("SET LOCAL lock_timeout = '500ms'")
            assert {:ok, _} = PersonalInvitation.resend(link)
            {:ok, request}
          end)

        assert {:error, :not_pending} = Task.await(request)
      after
        Repo.delete!(ctx.company)
        Repo.delete!(ctx.recipient)
        Repo.delete!(ctx.account)
      end
    end)
  end

  defp assert_waiting_on_account(pid, attempts) do
    %{rows: [[blocked]]} = Repo.query!("SELECT pg_backend_pid() = ANY(pg_blocking_pids($1))", [pid])

    unless blocked do
      assert attempts > 0, "code request did not wait for the account"
      Process.sleep(10)
      assert_waiting_on_account(pid, attempts - 1)
    end
  end

  defp invite(ctx, email \\ @email) do
    person = Operately.PeopleFixtures.person_fixture(%{company_id: ctx.company.id, email: email})
    {:ok, link} = PersonalInvitation.create(ctx.creator, person)
    link
  end

  defp verify(link, proof) do
    InvitationVerification.with_identity(link, proof, fn _, _, account -> {:ok, account} end)
  end

  defp send_code(link) do
    assert :ok = InvitationVerification.send_code(link)
    assert_receive {:email, %Swoosh.Email{to: [{"", @email}], subject: "Operately confirmation code: " <> code}}
    code
  end

  defp age_sends(link) do
    Repo.update_all(from(c in InvitationCode, where: c.invite_link_id == ^link.id), set: [sent_at: DateTime.add(DateTime.utc_now(:second), -61)])
  end

  defp google_auth(email, verified) do
    %Ueberauth.Auth{
      provider: :google,
      strategy: Ueberauth.Strategy.Google,
      info: %Ueberauth.Auth.Info{email: email},
      extra: %Ueberauth.Auth.Extra{raw_info: %{user: %{"email" => email, "email_verified" => verified}}}
    }
  end

  defp set_config(key, value) do
    previous = Application.get_env(:operately, key)
    on_exit(fn -> Application.put_env(:operately, key, previous) end)
    Application.put_env(:operately, key, value)
  end
end
