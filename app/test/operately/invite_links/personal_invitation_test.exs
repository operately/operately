defmodule Operately.InviteLinks.PersonalInvitationTest do
  use Operately.DataCase

  alias Ecto.Adapters.SQL.Sandbox
  alias Operately.InviteLinks
  alias Operately.InviteLinks.{InviteLink, PersonalInvitation}
  alias Operately.People.Person
  alias Operately.PeopleFixtures

  test "binds the invited address and existing account without linking the person" do
    ctx = Factory.setup(%{}) |> Factory.add_account(:recipient)
    person = invitee(ctx, "  #{String.upcase(ctx.recipient.email)}  ")

    assert {:ok, link} = PersonalInvitation.create(ctx.creator, person, :manual)
    assert link.invited_email == ctx.recipient.email
    assert link.intended_account_id == ctx.recipient.id
    assert is_nil(Repo.reload!(person).account_id)
    assert PersonalInvitation.pending?(person)
    assert {:ok, ^link} = InviteLinks.get_personal_invite_link_by_token(link.token)
    assert_in_delta DateTime.diff(link.expires_at, DateTime.utc_now()), 86_400, 5

    Repo.update!(change(ctx.recipient, email: "changed@example.com"))
    assert {:error, :recipient_changed} = PersonalInvitation.resend(link, :manual)
    assert Repo.reload!(link).token == link.token
  end

  test "expiry keeps the reservation until resend or cancellation" do
    ctx = Factory.setup(%{})
    person = invitee(ctx)
    refute PersonalInvitation.pending?(person)
    assert {:ok, link} = PersonalInvitation.create(ctx.creator, person, :manual)
    assert is_nil(link.intended_account_id)
    expired = Repo.update!(change(link, expires_at: DateTime.add(DateTime.utc_now(:second), -60)))
    assert {:error, :invite_link_expired} = InviteLinks.validate_personal_invite_link(expired)
    assert PersonalInvitation.pending?(person)
    assert {:error, :already_invited} = PersonalInvitation.create(ctx.creator, invitee(ctx), :manual)

    assert {:ok, renewed} = PersonalInvitation.resend(expired, :manual)
    assert renewed.id == expired.id
    assert {:ok, ^renewed} = InviteLinks.validate_personal_invite_link(renewed)
    assert {:error, :not_found} = InviteLinks.get_invite_link_by_token(expired.token)
    assert {:error, :not_pending} = PersonalInvitation.cancel(expired)
    assert {:ok, removed} = PersonalInvitation.cancel(renewed)
    assert removed.id == person.id
    refute Repo.get(Person, person.id)
    refute Repo.get(InviteLink, renewed.id)
    assert {:ok, _} = PersonalInvitation.create(ctx.creator, invitee(ctx), :manual)
  end

  test "the same address can be invited independently by two companies" do
    acme = Factory.setup(%{})
    globex = Factory.setup(%{})
    alice = invitee(acme)
    assert {:error, :invalid_recipient} = PersonalInvitation.create(globex.creator, alice, :manual)
    assert {:ok, first} = PersonalInvitation.create(acme.creator, alice, :manual)
    assert {:ok, second} = PersonalInvitation.create(globex.creator, invitee(globex), :manual)
    assert {:ok, _} = PersonalInvitation.cancel(first)
    assert Repo.reload!(second).is_active
  end

  test "a change to the invited address cannot redirect the invitation" do
    ctx = Factory.setup(%{})
    person = invitee(ctx)
    {:ok, link} = PersonalInvitation.create(ctx.creator, person, :manual)
    Repo.update!(change(person, email: "changed@example.com"))

    assert {:error, :recipient_changed} = PersonalInvitation.resend(link, :manual)
    assert {:error, :already_invited} = PersonalInvitation.create(ctx.creator, person, :manual)
    assert {:ok, _} = PersonalInvitation.cancel(link)
  end

  test "stale actions cannot resend or cancel after account linking" do
    ctx = Factory.setup(%{}) |> Factory.add_account(:recipient)
    person = invitee(ctx, ctx.recipient.email)
    {:ok, link} = PersonalInvitation.create(ctx.creator, person, :manual)
    Repo.update!(change(person, account_id: ctx.recipient.id))

    refute PersonalInvitation.pending?(person)
    assert {:error, :not_pending} = PersonalInvitation.resend(link, :manual)
    assert {:error, :not_pending} = PersonalInvitation.cancel(link)
    assert Repo.reload!(person).account_id == ctx.recipient.id
  end

  test "legacy links remain on the original lifecycle" do
    ctx = Factory.setup(%{})
    link = Operately.InviteLinksFixtures.personal_invite_link_fixture(%{company_id: ctx.company.id, author_id: ctx.creator.id})

    assert is_nil(link.invited_email)
    assert {:error, :not_pending} = PersonalInvitation.cancel(link)
    assert {:ok, _} = InviteLinks.refresh_personal_invite_link(link)
  end

  test "a competing invitation waits for creation or acceptance before checking the reservation" do
    Sandbox.unboxed_run(Repo, fn ->
      ctx = Factory.setup(%{}) |> Factory.add_account(:recipient)

      try do
        person = invitee(ctx, ctx.recipient.email)

        {:ok, {link, duplicate}} =
          Repo.transact(fn ->
            {:ok, link} = PersonalInvitation.create(ctx.creator, person, :manual)
            {:ok, {link, competing_invitation(ctx)}}
          end)

        assert {:error, :already_invited} = Task.await(duplicate)

        {:ok, during_acceptance} =
          Repo.transact(fn ->
            Repo.update!(change(person, account_id: ctx.recipient.id))
            Repo.update!(change(link, is_active: false))
            {:ok, competing_invitation(ctx)}
          end)

        assert {:error, :already_member} = Task.await(during_acceptance)
        refute Repo.exists?(from p in Person, where: p.company_id == ^ctx.company.id and is_nil(p.account_id))
      after
        Repo.delete!(ctx.company)
        Repo.delete!(ctx.recipient)
        Repo.delete!(ctx.account)
      end
    end)
  end

  defp competing_invitation(ctx) do
    parent = self()

    task =
      Task.async(fn ->
        Sandbox.unboxed_run(Repo, fn ->
          Repo.transact(fn ->
            person = invitee(ctx, " #{String.upcase(ctx.recipient.email)} ")
            %{rows: [[pid]]} = Repo.query!("SELECT pg_backend_pid()")
            send(parent, {:inviting, pid})
            PersonalInvitation.create(ctx.creator, person, :manual)
          end)
        end)
      end)

    assert_receive {:inviting, pid}, 5_000
    assert_waiting_on_reservation(pid, 100)
    task
  end

  defp assert_waiting_on_reservation(pid, attempts) do
    %{rows: [[blocked]]} = Repo.query!("SELECT pg_backend_pid() = ANY(pg_blocking_pids($1))", [pid])

    unless blocked do
      assert attempts > 0, "competing invitation did not wait for the reservation"
      Process.sleep(10)
      assert_waiting_on_reservation(pid, attempts - 1)
    end
  end

  defp invitee(ctx, email \\ "alice@example.com") do
    PeopleFixtures.person_fixture(%{company_id: ctx.company.id, email: email})
  end
end
