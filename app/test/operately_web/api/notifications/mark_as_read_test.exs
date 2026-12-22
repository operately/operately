defmodule OperatelyWeb.Api.Notifications.MarkAsReadTest do
  use OperatelyWeb.TurboCase

  import Operately.ActivitiesFixtures
  import Operately.NotificationsFixtures
  import Operately.PeopleFixtures

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:notifications, :mark_as_read], %{})
    end

    test "missing or unowned notifications return 404 without changing read state", ctx do
      ctx = register_and_log_in_account(ctx)
      someone_else = person_fixture(company_id: ctx.person.company_id)
      own = unread_notification(ctx.person)
      other = unread_notification(someone_else)

      assert mutation(ctx.conn, [:notifications, :mark_as_read], %{id: Ecto.UUID.generate()}) == not_found_response()
      assert mutation(ctx.conn, [:notifications, :mark_as_read], %{id: other.id}) == not_found_response()

      assert %{read: false, read_at: nil} = Repo.reload!(own)
      assert %{read: false, read_at: nil} = Repo.reload!(other)
    end
  end

  describe "mark_as_read" do
    setup :register_and_log_in_account

    test "marking your own notification as read succeeds on repeated requests", ctx do
      notification = unread_notification(ctx.person)

      for _ <- 1..2 do
        assert {200, %{}} = mutation(ctx.conn, [:notifications, :mark_as_read], %{id: notification.id})
        assert Repo.reload!(notification).read
      end
    end
  end

  defp unread_notification(person) do
    activity = activity_fixture(author_id: person.id)
    notification_fixture(person_id: person.id, activity_id: activity.id, read: false, read_at: nil)
  end
end
