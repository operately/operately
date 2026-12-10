defmodule OperatelyWeb.Api.Notifications.ListTest do
  use OperatelyWeb.TurboCase

  import Operately.KpisFixtures
  import Ecto.Query

  setup ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_space_member(:recipient, :space)

    Repo.delete_all(Operately.Notifications.Notification)
    kpi = kpi_fixture(ctx.creator, space_id: ctx.space.id, champion_id: ctx.recipient.id)
    entry = kpi_entry_fixture(ctx.creator, kpi)

    activity =
      Repo.one!(
        from(a in Operately.Activities.Activity,
          where: a.action == "kpi_entry_logged" and a.content["entry_id"] == ^entry.id
        )
      )

    notification =
      Repo.one!(
        from(n in Operately.Notifications.Notification,
          where: n.person_id == ^ctx.recipient.id and n.activity_id == ^activity.id
        )
      )

    Map.merge(ctx, %{kpi: kpi, entry: entry, activity: activity, notification: notification})
  end

  test "a reaction notification links to the exact comment", ctx do
    ctx =
      ctx
      |> Factory.add_messages_board(:board, :space)
      |> Factory.add_message(:message, :board)
      |> Factory.preload(:message, :space)
      |> Factory.add_comment(:comment, :message, creator: ctx.recipient)
      |> Factory.log_in_person(:recipient)

    assert {:ok, _} = Operately.Operations.ReactionAdding.run(ctx.creator, ctx.comment.id, :comment, "👍")
    assert {200, %{notifications: notifications}} = query(ctx.conn, [:notifications, :list], %{})

    assert [%{activity: %{content: content}}] = Enum.filter(notifications, &(&1.activity.action == "reaction_received"))
    assert content.target_type == "comment"
    assert content.reactor_count == 1
    assert content.path == Paths.message_path(ctx.company, ctx.message, ctx.comment)
  end

  test "a reaction to a KPI update comment links to the update thread", ctx do
    ctx =
      ctx
      |> Factory.preload(:entry, kpi: :space)
      |> Factory.add_comment(:comment, :entry, creator: ctx.recipient)
      |> Factory.log_in_person(:recipient)

    assert {:ok, _} = Operately.Operations.ReactionAdding.run(ctx.creator, ctx.comment.id, :comment, "👍")
    assert {200, %{notifications: notifications}} = query(ctx.conn, [:notifications, :list], %{})

    assert [%{activity: %{content: content}}] = Enum.filter(notifications, &(&1.activity.action == "reaction_received"))
    assert content.path ==
             Paths.space_kpi_path(ctx.company, ctx.space, ctx.kpi) <>
               "?entryId=" <> Paths.kpi_entry_id(ctx.entry) <> "#" <> Paths.comment_id(ctx.comment)
  end

  test "direct reactions to check-ins, retrospectives, activity threads, and Docs & Files notify their author", ctx do
    ctx =
      ctx
      |> Factory.add_project(:project, :space)
      |> Factory.add_project_check_in(:check_in, :project, :creator)
      |> Factory.add_project_retrospective(:retrospective, :project, :creator)
      |> Factory.pause_project(:project)
      |> Factory.add_goal(:goal, :space)
      |> Factory.add_goal_update(:goal_update, :goal, :creator)
      |> Factory.add_resource_hub(:hub, :space, :creator)
      |> Factory.add_document(:document, :hub)
      |> Factory.add_file(:file, :hub)
      |> Factory.add_link(:link, :hub)
      |> Factory.log_in_person(:creator)

    activity =
      Repo.one!(
        from(a in Operately.Activities.Activity,
          where: a.action == "project_pausing" and a.content["project_id"] == ^ctx.project.id,
          preload: [:comment_thread]
        )
      )

    targets = [
      {:project_check_in, ctx.check_in, Paths.project_check_in_path(ctx.company, ctx.check_in)},
      {:project_retrospective, ctx.retrospective, Paths.project_retrospective_path(ctx.company, ctx.project)},
      {:goal_update, ctx.goal_update, Paths.goal_check_in_path(ctx.company, ctx.goal_update)},
      {:comment_thread, activity.comment_thread, Paths.project_activity_path(ctx.company, activity)},
      {:resource_hub_document, ctx.document, Paths.document_path(ctx.company, ctx.document)},
      {:resource_hub_file, ctx.file, Paths.file_path(ctx.company, ctx.file)},
      {:resource_hub_link, ctx.link, Paths.link_path(ctx.company, ctx.link)}
    ]

    reactor = Factory.log_in_person(ctx, :recipient)

    for {type, target, _path} <- targets do
      assert {200, _} =
               mutation(reactor.conn, [:reactions, :create], %{
                 entity_id: Operately.ShortUuid.encode!(target.id),
                 entity_type: Atom.to_string(type),
                 emoji: "👍"
               })
    end

    assert {200, %{notifications: notifications}} = query(ctx.conn, [:notifications, :list], %{})

    actual =
      for %{activity: %{action: "reaction_received", content: content}, read: false} <- notifications, into: %{} do
        {content.target_type, content.path}
      end

    assert actual == Map.new(targets, fn {type, _target, path} -> {Atom.to_string(type), path} end)
  end

  test "removal rejects retained browser sessions before hydrating current check-in content", ctx do
    ctx =
      ctx
      |> Factory.add_project(:project, :space)
      |> Factory.submit_project_check_in(:check_in, :project, :creator)
      |> Factory.preload(:recipient, :account)
      |> Factory.log_in_person(:recipient)

    ctx.recipient.account
    |> Ecto.Changeset.change(first_login_at: DateTime.utc_now() |> DateTime.truncate(:second))
    |> Repo.update!()

    activity =
      Repo.one!(
        from(a in Operately.Activities.Activity,
          where: a.action == "project_check_in_submitted" and a.content["check_in_id"] == ^ctx.check_in.id
        )
      )

    notification = Repo.insert!(%Operately.Notifications.Notification{activity_id: activity.id, person_id: ctx.recipient.id})
    control = Repo.insert!(%Operately.Notifications.Notification{activity_id: activity.id, person_id: ctx.creator.id})
    token = get_session(ctx.conn, :account_token)

    assert {200, %{notifications: notifications}} = query(ctx.conn, [:notifications, :list], %{})
    assert Enum.any?(notifications, &(&1.id == notification.id))
    assert ctx.check_in.state == :published

    assert {:ok, removed} = Operately.Operations.CompanyMemberRemoving.run(ctx.creator, Operately.Repo.reload(ctx.recipient))
    refute Operately.People.Person.active?(removed)
    assert Repo.get!(Operately.People.Person, ctx.recipient.id)
    assert Repo.get!(Operately.Notifications.Notification, notification.id)
    assert Operately.People.get_account_by_session_token(token).id == ctx.recipient.account_id

    author = Factory.log_in_person(ctx, :creator)
    marker = "fresh-private-description-after-removal"

    assert {200, _} =
             mutation(author.conn, [:projects, :update_check_in], %{
               check_in_id: Paths.project_check_in_id(ctx.check_in),
               status: "on_track",
               description: Operately.Support.RichText.rich_text(marker, :as_string)
             })

    assert {200, %{notifications: active_notifications}} = query(author.conn, [:notifications, :list], %{})
    updated = Enum.find(active_notifications, &(&1.id == control.id))
    assert updated.activity.content.check_in.id == Paths.project_check_in_id(ctx.check_in)
    assert Jason.encode!(updated.activity.content.check_in.description) =~ marker

    assert {404, response} = query(ctx.conn, [:notifications, :list], %{})
    refute is_map(response) and Map.has_key?(response, :notifications)
    refute Jason.encode!(response) =~ marker
  end

  test "requires authentication", ctx do
    assert {401, _} = query(ctx.conn, [:notifications, :list], %{page: 1, per_page: 100})
  end

  test "returns a persisted logged KPI notification with its content and read state", ctx do
    {:ok, notification} = Operately.Notifications.mark_as_read(ctx.notification)
    ctx = Factory.log_in_person(ctx, :recipient)

    assert {200, %{notifications: results}} =
             query(ctx.conn, [:notifications, :list], %{page: 1, per_page: 100})

    result = Enum.find(results, &(&1.id == notification.id))
    assert result.id == notification.id
    assert result.read
    assert result.read_at == Serializer.serialize(notification.read_at)
    assert result.activity.id == Paths.activity_id(ctx.activity)
    assert result.activity.action == "kpi_entry_logged"
    assert result.activity.author.id == Paths.person_id(ctx.creator)

    content = result.activity.content
    assert content.__typename == "activity_content_kpi_entry_logged"
    assert content.space.id == Paths.space_id(ctx.space)
    assert content.kpi.id == Paths.kpi_id(ctx.kpi)
    assert content.entry.id == Paths.kpi_entry_id(ctx.entry)
    assert content.value == 42.0
    assert is_number(content.value)
    assert content.period == "2026-01-01"
  end

  test "keeps supported notifications, newest-first ordering, and pagination", ctx do
    created =
      Repo.one!(
        from(a in Operately.Activities.Activity,
          where: a.action == "kpi_created" and a.content["kpi_id"] == ^ctx.kpi.id
        )
      )

    older =
      Repo.one!(
        from(n in Operately.Notifications.Notification,
          where: n.person_id == ^ctx.recipient.id and n.activity_id == ^created.id
        )
      )

    Repo.update_all(from(n in Operately.Notifications.Notification, where: n.id == ^older.id),
      set: [inserted_at: ~N[2026-01-01 00:00:00]]
    )

    ctx = Factory.log_in_person(ctx, :recipient)

    assert {200, %{notifications: [logged, supported]}} =
             query(ctx.conn, [:notifications, :list], %{page: 1, per_page: 100})

    assert logged.id == ctx.notification.id
    refute logged.read
    assert logged.read_at == nil
    assert supported.id == older.id
    assert supported.activity.action == "kpi_created"

    assert {200, %{notifications: [first]}} =
             query(ctx.conn, [:notifications, :list], %{page: 1, per_page: 1})

    assert first.id == logged.id

    assert {200, %{notifications: [second]}} =
             query(ctx.conn, [:notifications, :list], %{page: 2, per_page: 1})

    assert second.id == supported.id

    assert {200, %{notifications: []}} =
             query(ctx.conn, [:notifications, :list], %{page: 3, per_page: 1})
  end

  test "does not expose another recipient's notifications", ctx do
    ctx = Factory.log_in_person(ctx, :creator)

    assert {200, %{notifications: []}} =
             query(ctx.conn, [:notifications, :list], %{page: 1, per_page: 100})
  end

  test "notification activities include loaded task assignee arrays", ctx do
    ctx =
      ctx
      |> Factory.log_in_person(:creator)
      |> Factory.add_company_member(:assignee)
      |> Factory.preload(:space, :access_context)
      |> Factory.create_space_task(:task, :space)

    activity =
      Repo.insert!(%Operately.Activities.Activity{
        action: "task_assignee_updating",
        author_id: ctx.creator.id,
        access_context_id: ctx.space.access_context.id,
        content: %{
          company_id: ctx.company.id,
          space_id: ctx.space.id,
          task_id: ctx.task.id,
          added_assignee_ids: [ctx.assignee.id],
          removed_assignee_ids: [ctx.creator.id]
        }
      })

    Repo.insert!(%Operately.Notifications.Notification{activity_id: activity.id, person_id: ctx.creator.id})

    assert {200, res} = query(ctx.conn, [:notifications, :list], %{})
    assert [%{activity: %{content: content}}] = res.notifications
    assert content.added_assignees == [Serializer.serialize(ctx.assignee)]
    assert content.removed_assignees == [Serializer.serialize(ctx.creator)]
  end
end
