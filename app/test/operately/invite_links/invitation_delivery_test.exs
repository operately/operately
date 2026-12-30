defmodule Operately.InviteLinks.InvitationDeliveryTest do
  use Operately.DataCase
  use Oban.Testing, repo: Operately.Repo

  import Mock
  alias Operately.InviteLinks.{InvitationDelivery, PersonalInvitation}

  setup do
    ctx = Factory.setup(%{})
    person = Operately.PeopleFixtures.person_fixture(%{company_id: ctx.company.id, email: "invitee@example.com"})
    Map.put(ctx, :invitee, person)
  end

  test "an import rollback also removes the queued invitation", ctx do
    Oban.Testing.with_testing_mode(:manual, fn ->
      assert {:error, :rollback} =
               Repo.transact(fn ->
                 assert {:ok, _} = InvitationDelivery.create(ctx.creator, ctx.invitee, :email)
                 {:error, :rollback}
               end)

      refute_enqueued(worker: InvitationDelivery)
      refute PersonalInvitation.pending?(ctx.invitee)
    end)
  end

  test "jobs cannot send replacement links or expose tokens in errors", ctx do
    Oban.Testing.with_testing_mode(:manual, fn ->
      assert {:ok, link} = InvitationDelivery.create(ctx.creator, ctx.invitee, :email)
      assert [job] = all_enqueued(worker: InvitationDelivery)
      refute inspect(job.args) =~ link.token

      with_mock OperatelyEmail.Mailers.BaseMailer, [:passthrough], deliver_now: fn _ -> {:error, link.token} end do
        assert {:error, :delivery_failed} = InvitationDelivery.perform(job)
        assert_called(OperatelyEmail.Mailers.BaseMailer.deliver_now(:_))
      end

      assert Repo.reload!(link).delivery == :email
      assert {:ok, _} = PersonalInvitation.resend(link, :email)
      assert :ok = InvitationDelivery.perform(job)
      refute_received {:email, _}
    end)
  end

  test "unavailable settings do not change email delivery to manual", ctx do
    {:ok, link} = PersonalInvitation.create(ctx.creator, ctx.invitee, :email)

    with_mock Operately.SystemSettings.Cache, refresh: fn -> raise "unavailable" end do
      assert {:error, :delivery_unavailable} = InvitationDelivery.resend(link)
      assert Repo.reload!(link).token == link.token
    end
  end
end
