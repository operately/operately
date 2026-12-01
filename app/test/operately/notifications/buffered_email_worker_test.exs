defmodule Operately.Notifications.BufferedEmailWorkerTest do
  use Operately.DataCase

  import Mock
  import Swoosh.TestAssertions

  import Operately.ActivitiesFixtures
  import Operately.NotificationsFixtures

  alias Operately.Notifications
  alias Operately.Notifications.BufferedEmailWorker

  setup ctx do
    ctx = Factory.setup(ctx)
    ctx = Factory.add_space(ctx, :space)

    {:ok, batch} =
      Notifications.create_email_batch(%{
        person_id: ctx.creator.id,
        status: :scheduled,
        window_minutes: 5,
        window_started_at: ~N[2026-04-02 10:00:00],
        send_at: ~N[2026-04-02 10:05:00]
      })

    Map.put(ctx, :batch, batch)
  end

  test "mixed-language recipients get localized buffered items", ctx do
    ctx =
      ctx
      |> Factory.add_project(:project, :space, name: "Project <literal>")
      |> Factory.add_company_member(:portuguese)
      |> Factory.add_company_member(:german)
      |> Factory.add_company_member(:russian)
      |> Factory.add_company_member(:french)
      |> Factory.add_company_member(:spanish)
    {:ok, _} = Operately.People.update_person(ctx.portuguese, %{language: "pt-BR"})
    {:ok, _} = Operately.People.update_person(ctx.german, %{language: "de"})
    {:ok, _} = Operately.People.update_person(ctx.russian, %{language: "ru"})
    {:ok, _} = Operately.People.update_person(ctx.french, %{language: "fr"})
    {:ok, _} = Operately.People.update_person(ctx.spanish, %{language: "es"})
    activities = for action <- ["project_created", "project_archived"] do
      activity_fixture(author_id: ctx.creator.id, action: action, content: %{"project_id" => ctx.project.id})
    end
    previous_locale = Gettext.get_locale(OperatelyWeb.Gettext)

    for {person, subject, headline} <- [
          {ctx.portuguese, "2 atualizações em Project <literal>", "arquivou o projeto"},
          {ctx.german, "2 Updates in Project <literal>", "hat das Projekt archiviert"},
          {ctx.russian, "2 обновления в «Project <literal>»", "проект архивирован"},
          {ctx.french, "2 mises à jour dans Project <literal>", "a archivé le projet"},
          {ctx.spanish, "2 actualizaciones en Project <literal>", "archivó el proyecto"},
          {ctx.creator, "2 updates in Project <literal>", "archived the project"},
          {ctx.portuguese, "2 atualizações em Project <literal>", "arquivou o projeto"}
        ] do
      deliver_localized_batch(person, activities, subject, headline)
      assert Gettext.get_locale(OperatelyWeb.Gettext) == previous_locale
    end

    assert Operately.People.get_person!(ctx.french.id).language == "fr"
    assert Operately.People.get_person!(ctx.spanish.id).language == "es"
    assert Operately.People.get_person!(ctx.russian.id).language == "ru"
    assert Operately.People.get_person!(ctx.german.id).language == "de"
    assert Operately.People.get_person!(ctx.portuguese.id).language == "pt-BR"
    assert Gettext.get_locale(OperatelyWeb.Gettext) == previous_locale
  end

  defp deliver_localized_batch(person, activities, subject, headline) do
    {:ok, batch} = Notifications.create_email_batch(%{
      person_id: person.id, status: :scheduled, window_minutes: 5,
      window_started_at: ~N[2026-04-02 10:00:00], send_at: ~N[2026-04-02 10:05:00]
    })
    notifications = for activity <- activities do
      notification_fixture(activity_id: activity.id, person_id: person.id, email_batch_id: batch.id, email_sent: false, email_sent_at: nil)
    end
    flush_emails()
    assert :ok = BufferedEmailWorker.perform(%{args: %{"email_batch_id" => batch.id}})
    assert_email_sent(fn email ->
      assert email.to == [{"", person.email}]
      assert email.subject == subject
      assert email.html_body =~ headline
      assert email.text_body =~ headline
      assert email.html_body =~ "Project &lt;literal&gt;"
      assert email.text_body =~ "Project <literal>"
      refute email.html_body =~ "<literal>"
      true
    end)
    assert Notifications.get_email_batch!(batch.id).status == :sent
    assert Enum.all?(Notifications.list_notifications(Enum.map(notifications, & &1.id)), & &1.email_sent)
  end

  test "single-item batch uses existing email template", ctx do
    ctx = Factory.add_project(ctx, :project, :space)
    activity = activity_fixture(author_id: ctx.creator.id, action: "project_created", content: %{"project_id" => ctx.project.id})

    notification =
      notification_fixture(
        activity_id: activity.id,
        person_id: ctx.creator.id,
        email_batch_id: ctx.batch.id,
        email_sent: false,
        email_sent_at: nil
      )

    with_mocks([
      {OperatelyEmail.Emails.ProjectCreatedEmail, [:passthrough], [send: fn _person, _activity -> {:ok, :delivered} end]}
    ]) do
      assert :ok = BufferedEmailWorker.perform(%{args: %{"email_batch_id" => ctx.batch.id}})

      assert_called(OperatelyEmail.Emails.ProjectCreatedEmail.send(:_, :_))
    end

    batch = Notifications.get_email_batch!(ctx.batch.id)
    updated_notification = Notifications.get_notification!(notification.id)

    assert batch.status == :sent
    refute is_nil(batch.sent_at)
    assert updated_notification.email_sent
    refute is_nil(updated_notification.email_sent_at)
  end

  for count <- [1, 2] do
    test "skips a queued #{count}-item batch after the recipient is removed", ctx do
      ctx = ctx |> Factory.add_project(:project, :space) |> Factory.add_company_member(:admin)
      account = Operately.People.get_account!(ctx.creator.account_id)
      Operately.People.mark_account_first_login(account)
      notifications = Enum.map(1..unquote(count), fn _ -> project_created_notification(ctx) end)

      assert {:ok, %{suspended: true}} = Operately.Operations.CompanyMemberRemoving.run(ctx.admin, ctx.creator)
      flush_emails()

      assert :ok = BufferedEmailWorker.perform(%{args: %{"email_batch_id" => ctx.batch.id}})
      batch = Notifications.get_email_batch!(ctx.batch.id)
      assert batch.status == :skipped
      assert is_nil(batch.sent_at)
      assert is_nil(batch.error)

      for notification <- notifications do
        notification = Notifications.get_notification!(notification.id)
        refute notification.email_sent
        assert is_nil(notification.email_sent_at)
      end

      assert :ok = BufferedEmailWorker.perform(%{args: %{"email_batch_id" => ctx.batch.id}})
      refute_email_sent()
    end
  end

  test "multi-item batch renders digest email", ctx do
    ctx =
      ctx
      |> Factory.add_project(:project, :space)
      |> Factory.add_project_check_in(:first_check_in, :project, :creator)
      |> Factory.add_project_check_in(:second_check_in, :project, :creator)

    ctx = %{ctx | first_check_in: with_check_in_description(ctx.first_check_in), second_check_in: with_check_in_description(ctx.second_check_in)}
    activity_one = activity_fixture(author_id: ctx.creator.id, action: "project_check_in_submitted", content: %{"project_id" => ctx.project.id, "check_in_id" => ctx.first_check_in.id})
    activity_two = activity_fixture(author_id: ctx.creator.id, action: "project_check_in_submitted", content: %{"project_id" => ctx.project.id, "check_in_id" => ctx.second_check_in.id})

    notification_one =
      notification_fixture(
        activity_id: activity_one.id,
        person_id: ctx.creator.id,
        email_batch_id: ctx.batch.id,
        email_sent: false,
        email_sent_at: nil
      )

    notification_two =
      notification_fixture(
        activity_id: activity_two.id,
        person_id: ctx.creator.id,
        email_batch_id: ctx.batch.id,
        email_sent: false,
        email_sent_at: nil
      )

    with_mocks([
      {OperatelyEmail.Mailers.DigestMailer, [:passthrough],
       [
         send: fn _person, _batch, items ->
           assert Enum.map(items, & &1.parent_id) == [ctx.project.id, ctx.project.id]

           assert MapSet.new(items, & &1.item_url) ==
                    MapSet.new([ctx.first_check_in, ctx.second_check_in], fn check_in ->
                      OperatelyWeb.Paths.project_check_in_path(ctx.company, check_in) |> OperatelyWeb.Paths.to_url()
                    end)

           {:ok, :delivered}
         end
       ]}
    ]) do
      assert :ok = BufferedEmailWorker.perform(%{args: %{"email_batch_id" => ctx.batch.id}})

      assert_called(OperatelyEmail.Mailers.DigestMailer.send(:_, :_, :_))
    end

    batch = Notifications.get_email_batch!(ctx.batch.id)
    notifications = Notifications.list_notifications([notification_one.id, notification_two.id])

    assert batch.status == :sent
    refute is_nil(batch.sent_at)
    assert Enum.all?(notifications, & &1.email_sent)
    assert Enum.all?(notifications, &(not is_nil(&1.email_sent_at)))
  end

  defp with_check_in_description(check_in) do
    check_in
    |> Ecto.Changeset.change(description: Operately.Support.RichText.rich_text("Check-in progress"))
    |> Repo.update!()
  end

  test "digest groups activities by parent resource", ctx do
    ctx = Factory.add_project(ctx, :project, :space)
    ctx = Factory.add_goal(ctx, :goal, :space)

    activity_one = activity_fixture(author_id: ctx.creator.id, action: "project_created", content: %{"project_id" => ctx.project.id})
    activity_two = activity_fixture(author_id: ctx.creator.id, action: "goal_created", content: %{"goal_id" => ctx.goal.id})

    notification_fixture(
      activity_id: activity_one.id,
      person_id: ctx.creator.id,
      email_batch_id: ctx.batch.id,
      email_sent: false,
      email_sent_at: nil
    )

    notification_fixture(
      activity_id: activity_two.id,
      person_id: ctx.creator.id,
      email_batch_id: ctx.batch.id,
      email_sent: false,
      email_sent_at: nil
    )

    with_mocks([
      {OperatelyEmail.Mailers.DigestMailer, [:passthrough], [send: fn _person, _batch, items ->
        assert length(items) == 2
        assert Enum.any?(items, fn item -> item.parent_type == :project end)
        assert Enum.any?(items, fn item -> item.parent_type == :goal end)
        {:ok, :delivered}
      end]}
    ]) do
      assert :ok = BufferedEmailWorker.perform(%{args: %{"email_batch_id" => ctx.batch.id}})
    end
  end

  test "digest renders mixed project, goal, and space items while task and milestone items roll up to parent resources", ctx do
    ctx = Factory.add_goal(ctx, :goal, :space)
    ctx = Factory.add_project(ctx, :project, :space)
    ctx = Factory.add_project_milestone(ctx, :milestone, :project)
    ctx = Factory.add_project_task(ctx, :task, :milestone)
    ctx = Factory.create_space_task(ctx, :space_task, :space)

    activity_project = activity_fixture(author_id: ctx.creator.id, action: "project_created", content: %{"project_id" => ctx.project.id})
    activity_goal = activity_fixture(author_id: ctx.creator.id, action: "goal_created", content: %{"goal_id" => ctx.goal.id})
    activity_project_task = activity_fixture(author_id: ctx.creator.id, action: "task_adding", content: %{"task_id" => ctx.task.id})
    activity_space_task = activity_fixture(author_id: ctx.creator.id, action: "task_adding", content: %{"task_id" => ctx.space_task.id})
    activity_milestone = activity_fixture(author_id: ctx.creator.id, action: "milestone_due_date_updating", content: %{"milestone_id" => ctx.milestone.id})

    notification_fixture(activity_id: activity_project.id, person_id: ctx.creator.id, email_batch_id: ctx.batch.id, email_sent: false, email_sent_at: nil)
    notification_fixture(activity_id: activity_goal.id, person_id: ctx.creator.id, email_batch_id: ctx.batch.id, email_sent: false, email_sent_at: nil)
    notification_fixture(activity_id: activity_project_task.id, person_id: ctx.creator.id, email_batch_id: ctx.batch.id, email_sent: false, email_sent_at: nil)
    notification_fixture(activity_id: activity_space_task.id, person_id: ctx.creator.id, email_batch_id: ctx.batch.id, email_sent: false, email_sent_at: nil)
    notification_fixture(activity_id: activity_milestone.id, person_id: ctx.creator.id, email_batch_id: ctx.batch.id, email_sent: false, email_sent_at: nil)

    with_mocks([
      {OperatelyEmail.Mailers.DigestMailer, [:passthrough], [send: fn _person, _batch, items ->
        project_items = Enum.filter(items, &(&1.parent_type == :project))

        assert Enum.any?(items, &(&1.parent_type == :project))
        assert Enum.any?(items, &(&1.parent_type == :goal))
        assert Enum.any?(items, &(&1.parent_type == :space))
        refute Enum.any?(items, &(&1.parent_type == :task))
        refute Enum.any?(items, &(&1.parent_type == :milestone))
        assert length(project_items) >= 3
        {:ok, :delivered}
      end]}
    ]) do
      assert :ok = BufferedEmailWorker.perform(%{args: %{"email_batch_id" => ctx.batch.id}})
    end
  end

  test "keeps repeated mutation rows as separate digest items", ctx do
    activity_one = activity_fixture(author_id: ctx.creator.id, action: "project_description_changed")
    activity_two = activity_fixture(author_id: ctx.creator.id, action: "project_description_changed")

    notification_fixture(
      activity_id: activity_one.id,
      person_id: ctx.creator.id,
      email_batch_id: ctx.batch.id,
      email_sent: false,
      email_sent_at: nil
    )

    notification_fixture(
      activity_id: activity_two.id,
      person_id: ctx.creator.id,
      email_batch_id: ctx.batch.id,
      email_sent: false,
      email_sent_at: nil
    )

    with_mocks([
      {OperatelyEmail.Emails.ProjectDescriptionChangedEmail, [:passthrough], [buffered_item: fn _person, activity ->
        %{
          parent_id: "project-1",
          parent_type: :project,
          parent_name: "Project",
          headline: "updated the project description",
          excerpt_html: nil,
          excerpt_text: nil,
          item_url: "https://example.com/project-1",
          actor_name: "Alice",
          occurred_at: activity.inserted_at,
          coalesce_key: nil
        }
      end]},
      {OperatelyEmail.Mailers.DigestMailer, [:passthrough], [send: fn _person, _batch, items ->
        assert length(items) == 2
        {:ok, :delivered}
      end]}
    ]) do
      assert :ok = BufferedEmailWorker.perform(%{args: %{"email_batch_id" => ctx.batch.id}})
    end
  end

  test "renders mixed action families across project, goal, and space digest sections", ctx do
    activity_project = activity_fixture(author_id: ctx.creator.id, action: "project_description_changed")
    activity_goal = activity_fixture(author_id: ctx.creator.id, action: "goal_check_in")
    activity_discussion = activity_fixture(author_id: ctx.creator.id, action: "discussion_posting")
    activity_resource_hub = activity_fixture(author_id: ctx.creator.id, action: "resource_hub_link_created")

    notification_fixture(activity_id: activity_project.id, person_id: ctx.creator.id, email_batch_id: ctx.batch.id, email_sent: false, email_sent_at: nil)
    notification_fixture(activity_id: activity_goal.id, person_id: ctx.creator.id, email_batch_id: ctx.batch.id, email_sent: false, email_sent_at: nil)
    notification_fixture(activity_id: activity_discussion.id, person_id: ctx.creator.id, email_batch_id: ctx.batch.id, email_sent: false, email_sent_at: nil)
    notification_fixture(activity_id: activity_resource_hub.id, person_id: ctx.creator.id, email_batch_id: ctx.batch.id, email_sent: false, email_sent_at: nil)

    with_mocks([
      {OperatelyEmail.Emails.ProjectDescriptionChangedEmail, [:passthrough], [buffered_item: fn _person, activity ->
        %{
          parent_id: "project-1",
          parent_type: :project,
          parent_name: "Project",
          headline: "updated the project description",
          excerpt_html: nil,
          excerpt_text: nil,
          item_url: "https://example.com/project-1",
          actor_name: "Alice",
          occurred_at: activity.inserted_at,
          coalesce_key: nil
        }
      end]},
      {OperatelyEmail.Emails.GoalCheckInEmail, [:passthrough], [buffered_item: fn _person, activity ->
        %{
          parent_id: "goal-1",
          parent_type: :goal,
          parent_name: "Goal",
          headline: "submitted a goal check-in",
          excerpt_html: nil,
          excerpt_text: nil,
          item_url: "https://example.com/goal-1/check-ins/1",
          actor_name: "Alice",
          occurred_at: activity.inserted_at,
          coalesce_key: nil
        }
      end]},
      {OperatelyEmail.Emails.DiscussionPostingEmail, [:passthrough], [buffered_item: fn _person, activity ->
        %{
          parent_id: "space-1",
          parent_type: :space,
          parent_name: "Space",
          headline: "started the discussion",
          excerpt_html: nil,
          excerpt_text: nil,
          item_url: "https://example.com/discussions/1",
          actor_name: "Alice",
          occurred_at: activity.inserted_at,
          coalesce_key: nil
        }
      end]},
      {OperatelyEmail.Emails.ResourceHubLinkCreatedEmail, [:passthrough], [buffered_item: fn _person, activity ->
        %{
          parent_id: "space-1",
          parent_type: :space,
          parent_name: "Space",
          headline: "added the link \"Roadmap\"",
          excerpt_html: nil,
          excerpt_text: nil,
          item_url: "https://example.com/links/1",
          actor_name: "Alice",
          occurred_at: activity.inserted_at,
          coalesce_key: nil
        }
      end]},
      {OperatelyEmail.Mailers.DigestMailer, [:passthrough], [send: fn _person, _batch, items ->
        assert length(items) == 4
        assert Enum.any?(items, &(&1.parent_type == :project))
        assert Enum.any?(items, &(&1.parent_type == :goal))
        assert Enum.any?(items, &(&1.parent_type == :space))
        {:ok, :delivered}
      end]}
    ]) do
      assert :ok = BufferedEmailWorker.perform(%{args: %{"email_batch_id" => ctx.batch.id}})
    end
  end

  for count <- [1, 2] do
    test "skips a batch containing #{count} deleted check-in notifications", ctx do
      ctx = ctx |> Factory.add_goal(:goal, :space) |> Factory.add_goal_update(:check_in, :goal, :creator)
      notifications = Enum.map(1..unquote(count), fn _ -> check_in_notification(ctx, ctx.check_in) end)
      {:ok, _} = Operately.Operations.GoalCheckInDeleting.run(ctx.check_in)

      assert :ok = BufferedEmailWorker.perform(%{args: %{"email_batch_id" => ctx.batch.id}})

      batch = Notifications.get_email_batch!(ctx.batch.id)
      assert batch.status == :skipped
      assert is_nil(batch.sent_at)
      assert is_nil(batch.error)

      for notification <- notifications do
        notification = Notifications.get_notification!(notification.id)
        refute notification.email_sent
        assert is_nil(notification.email_sent_at)
      end

      assert :ok = BufferedEmailWorker.perform(%{args: %{"email_batch_id" => ctx.batch.id}})
      refute_email_sent()
    end
  end

  test "sends valid digest items while skipping a deleted check-in", ctx do
    ctx =
      ctx
      |> Factory.add_goal(:goal, :space)
      |> Factory.add_goal_update(:deleted_check_in, :goal, :creator)
      |> Factory.add_goal_update(:check_in, :goal, :creator)

    skipped = check_in_notification(ctx, ctx.deleted_check_in)
    sent = check_in_notification(ctx, ctx.check_in)
    {:ok, _} = Operately.Operations.GoalCheckInDeleting.run(ctx.deleted_check_in)

    with_mock OperatelyEmail.Mailers.DigestMailer, [:passthrough], send: fn _person, _batch, items ->
      assert [item] = items
      assert item.item_url =~ OperatelyWeb.Paths.goal_check_in_path(ctx.company, ctx.check_in)
      {:ok, :delivered}
    end do
      assert :ok = BufferedEmailWorker.perform(%{args: %{"email_batch_id" => ctx.batch.id}})
      assert_called(OperatelyEmail.Mailers.DigestMailer.send(:_, :_, :_))
    end

    assert Notifications.get_email_batch!(ctx.batch.id).status == :sent
    assert Notifications.get_notification!(sent.id).email_sent
    refute Notifications.get_notification!(skipped.id).email_sent
  end

  test "sends valid digest items while skipping a deleted task", ctx do
    ctx =
      ctx
      |> Factory.add_project(:project, :space)
      |> Factory.add_project_milestone(:milestone, :project)
      |> Factory.add_project_task(:task, :milestone)

    skipped = task_adding_notification(ctx, ctx.task)
    sent = project_created_notification(ctx)
    Operately.Repo.delete!(ctx.task)

    with_mock OperatelyEmail.Mailers.DigestMailer, [:passthrough],
      send: fn _person, _batch, items ->
        assert [item] = items
        assert item.parent_type == :project
        {:ok, :delivered}
      end do
      assert :ok = BufferedEmailWorker.perform(%{args: %{"email_batch_id" => ctx.batch.id}})
      assert_called(OperatelyEmail.Mailers.DigestMailer.send(:_, :_, :_))
    end

    assert Notifications.get_email_batch!(ctx.batch.id).status == :sent
    assert Notifications.get_notification!(sent.id).email_sent
    refute Notifications.get_notification!(skipped.id).email_sent
  end

  test "summarizes a batch of task creations in the same project", ctx do
    ctx =
      ctx
      |> Factory.add_project(:project, :space, name: "Website launch")
      |> Factory.add_project_milestone(:milestone, :project)
      |> Factory.add_project_task(:first_task, :milestone, name: "Write the script")
      |> Factory.add_project_task(:second_task, :milestone, name: "Record the video")

    for task <- [ctx.first_task, ctx.second_task], do: task_adding_notification(ctx, task)

    assert :ok = BufferedEmailWorker.perform(%{args: %{"email_batch_id" => ctx.batch.id}})

    assert_email_sent(fn email ->
      assert email.subject == "2 tasks created in Website launch"
      assert email.html_body =~ email.subject
      assert String.starts_with?(email.text_body, email.subject <> "\n")
      assert email.html_body =~ "Write the script"
      assert email.text_body =~ "Record the video"
      true
    end)
  end

  for type <- [:project, :goal] do
    for count <- [1, 2] do
      test "skips a batch containing #{count} deleted #{type} check-in comment notifications", ctx do
        ctx = setup_check_in_comment(ctx, unquote(type))
        notifications = Enum.map(1..unquote(count), fn _ -> check_in_comment_notification(ctx, ctx.comment) end)
        {:ok, _} = Operately.Updates.delete_comment(ctx.comment)

        assert :ok = BufferedEmailWorker.perform(%{args: %{"email_batch_id" => ctx.batch.id}})

        batch = Notifications.get_email_batch!(ctx.batch.id)
        assert batch.status == :skipped
        assert is_nil(batch.sent_at)
        assert is_nil(batch.error)

        for notification <- notifications do
          notification = Notifications.get_notification!(notification.id)
          refute notification.email_sent
          assert is_nil(notification.email_sent_at)
        end

        assert :ok = BufferedEmailWorker.perform(%{args: %{"email_batch_id" => ctx.batch.id}})
        refute_email_sent()
      end
    end

    test "delivers valid digest items while omitting a deleted #{type} check-in comment", ctx do
      ctx =
        ctx
        |> setup_check_in_comment(unquote(type))
        |> Factory.add_comment(:valid_comment, :check_in, content: Operately.Support.RichText.rich_text("Remaining comment"))

      skipped = check_in_comment_notification(ctx, ctx.comment)
      sent = check_in_comment_notification(ctx, ctx.valid_comment)
      {:ok, _} = Operately.Updates.delete_comment(ctx.comment)

      assert :ok = BufferedEmailWorker.perform(%{args: %{"email_batch_id" => ctx.batch.id}})

      assert_email_sent(fn email ->
        assert email.to == [{"", ctx.creator.email}]
        assert email.html_body =~ "Remaining comment"
        assert email.text_body =~ "Remaining comment"
        refute email.html_body =~ "Deleted comment"
        refute email.text_body =~ "Deleted comment"
        true
      end)

      batch = Notifications.get_email_batch!(ctx.batch.id)
      assert batch.status == :sent
      refute is_nil(batch.sent_at)
      assert is_nil(batch.error)
      assert Notifications.get_notification!(sent.id).email_sent
      refute Notifications.get_notification!(skipped.id).email_sent
    end
  end

  for count <- [1, 2] do
    test "skips a batch containing #{count} deleted document comment notifications", ctx do
      ctx = setup_document_comment(ctx)
      notifications = Enum.map(1..unquote(count), fn _ -> document_comment_notification(ctx, ctx.comment) end)
      {:ok, _} = Operately.Updates.delete_comment(ctx.comment)

      assert :ok = BufferedEmailWorker.perform(%{args: %{"email_batch_id" => ctx.batch.id}})

      batch = Notifications.get_email_batch!(ctx.batch.id)
      assert batch.status == :skipped
      assert is_nil(batch.sent_at)
      assert is_nil(batch.error)

      for notification <- notifications do
        notification = Notifications.get_notification!(notification.id)
        refute notification.email_sent
        assert is_nil(notification.email_sent_at)
      end

      assert :ok = BufferedEmailWorker.perform(%{args: %{"email_batch_id" => ctx.batch.id}})
      refute_email_sent()
    end
  end

  test "delivers valid digest items while omitting a deleted document comment", ctx do
    ctx =
      ctx
      |> setup_document_comment()
      |> Factory.add_comment(:valid_comment, :document, content: Operately.Support.RichText.rich_text("Remaining comment"))

    skipped = document_comment_notification(ctx, ctx.comment)
    sent = document_comment_notification(ctx, ctx.valid_comment)
    {:ok, _} = Operately.Updates.delete_comment(ctx.comment)

    assert :ok = BufferedEmailWorker.perform(%{args: %{"email_batch_id" => ctx.batch.id}})

    subject = "#{Operately.People.Person.short_name(ctx.creator)} commented on “#{ctx.document.name}”"

    assert_email_sent(fn email ->
      assert email.to == [{"", ctx.creator.email}]
      assert email.subject == subject
      assert email.html_body =~ subject
      assert String.starts_with?(email.text_body, subject <> "\n")
      assert email.html_body =~ "Remaining comment"
      assert email.text_body =~ "Remaining comment"
      refute email.html_body =~ "Deleted comment"
      refute email.text_body =~ "Deleted comment"
      true
    end)

    batch = Notifications.get_email_batch!(ctx.batch.id)
    assert batch.status == :sent
    refute is_nil(batch.sent_at)
    assert is_nil(batch.error)
    assert Notifications.get_notification!(sent.id).email_sent
    refute Notifications.get_notification!(skipped.id).email_sent
  end

  test "summarizes comments on one document and keeps the excerpts in the digest", ctx do
    ctx =
      ctx
      |> setup_document_comment()
      |> Factory.add_comment(:second_comment, :document, content: Operately.Support.RichText.rich_text("Second excerpt"))
      |> Factory.add_comment(:third_comment, :document, content: Operately.Support.RichText.rich_text("Third excerpt"))

    for comment <- [ctx.comment, ctx.second_comment, ctx.third_comment], do: document_comment_notification(ctx, comment)

    assert :ok = BufferedEmailWorker.perform(%{args: %{"email_batch_id" => ctx.batch.id}})

    assert_email_sent(fn email ->
      assert email.subject == "3 new comments on “#{ctx.document.name}”"
      assert email.html_body =~ email.subject
      assert String.starts_with?(email.text_body, email.subject <> "\n")
      assert email.html_body =~ "Second excerpt"
      assert email.text_body =~ "Third excerpt"
      true
    end)
  end

  test "delivers an individual project task comment email", ctx do
    ctx = setup_project_task_comment(ctx)
    notification = project_task_comment_notification(ctx, ctx.comment)

    assert :ok = BufferedEmailWorker.perform(%{args: %{"email_batch_id" => ctx.batch.id}})
    assert_email_sent(to: ctx.creator.email)
    assert Notifications.get_email_batch!(ctx.batch.id).status == :sent
    assert Notifications.get_notification!(notification.id).email_sent
  end

  for count <- [1, 2] do
    test "skips a batch containing #{count} deleted project task comment notifications", ctx do
      ctx = setup_project_task_comment(ctx)
      notifications = Enum.map(1..unquote(count), fn _ -> project_task_comment_notification(ctx, ctx.comment) end)
      {:ok, _} = Operately.Updates.delete_comment(ctx.comment)

      assert :ok = BufferedEmailWorker.perform(%{args: %{"email_batch_id" => ctx.batch.id}})

      batch = Notifications.get_email_batch!(ctx.batch.id)
      assert batch.status == :skipped
      assert is_nil(batch.sent_at)
      assert is_nil(batch.error)

      for notification <- notifications do
        notification = Notifications.get_notification!(notification.id)
        refute notification.email_sent
        assert is_nil(notification.email_sent_at)
      end

      assert :ok = BufferedEmailWorker.perform(%{args: %{"email_batch_id" => ctx.batch.id}})
      refute_email_sent()
    end
  end

  test "delivers valid digest items while omitting a deleted project task comment", ctx do
    ctx =
      ctx
      |> setup_project_task_comment()
      |> Factory.add_comment(:valid_comment, :task, content: Operately.Support.RichText.rich_text("Remaining comment"))

    skipped = project_task_comment_notification(ctx, ctx.comment)
    sent = project_task_comment_notification(ctx, ctx.valid_comment)
    {:ok, _} = Operately.Updates.delete_comment(ctx.comment)

    assert :ok = BufferedEmailWorker.perform(%{args: %{"email_batch_id" => ctx.batch.id}})

    assert_email_sent(fn email ->
      assert email.to == [{"", ctx.creator.email}]
      assert email.html_body =~ "Remaining comment"
      assert email.text_body =~ "Remaining comment"
      refute email.html_body =~ "Deleted comment"
      refute email.text_body =~ "Deleted comment"
      true
    end)

    batch = Notifications.get_email_batch!(ctx.batch.id)
    assert batch.status == :sent
    refute is_nil(batch.sent_at)
    assert is_nil(batch.error)
    assert Notifications.get_notification!(sent.id).email_sent
    refute Notifications.get_notification!(skipped.id).email_sent
  end

  defp setup_project_task_comment(ctx) do
    ctx
    |> Factory.add_project(:project, :space)
    |> Factory.add_project_milestone(:milestone, :project)
    |> Factory.add_project_task(:task, :milestone)
    |> Factory.preload(:task, :project)
    |> Factory.add_comment(:comment, :task, content: Operately.Support.RichText.rich_text("Deleted comment"))
  end

  defp project_task_comment_notification(ctx, comment) do
    activity =
      activity_fixture(
        author_id: ctx.creator.id,
        action: "project_task_commented",
        content: %{"task_id" => ctx.task.id, "comment_id" => comment.id}
      )

    notification_fixture(
      activity_id: activity.id,
      person_id: ctx.creator.id,
      email_batch_id: ctx.batch.id,
      email_sent: false,
      email_sent_at: nil
    )
  end

  defp setup_document_comment(ctx) do
    ctx
    |> Factory.add_resource_hub(:hub, :space, :creator)
    |> Factory.add_document(:document, :hub)
    |> Factory.preload(:document, [:node, :resource_hub])
    |> Factory.add_comment(:comment, :document, content: Operately.Support.RichText.rich_text("Deleted comment"))
  end

  defp document_comment_notification(ctx, comment) do
    activity =
      activity_fixture(
        author_id: ctx.creator.id,
        action: "resource_hub_document_commented",
        content: %{"document_id" => ctx.document.id, "comment_id" => comment.id}
      )

    notification_fixture(
      activity_id: activity.id,
      person_id: ctx.creator.id,
      email_batch_id: ctx.batch.id,
      email_sent: false,
      email_sent_at: nil
    )
  end

  defp setup_check_in_comment(ctx, type) do
    ctx =
      case type do
        :project -> ctx |> Factory.add_project(:project, :space) |> Factory.add_project_check_in(:check_in, :project, :creator)
        :goal -> ctx |> Factory.add_goal(:goal, :space) |> Factory.add_goal_update(:check_in, :goal, :creator) |> Factory.preload(:check_in, [:goal])
      end

    ctx
    |> Map.put(:check_in_type, type)
    |> Factory.add_comment(:comment, :check_in, content: Operately.Support.RichText.rich_text("Deleted comment"))
  end

  defp check_in_comment_notification(ctx, comment) do
    content =
      case ctx.check_in_type do
        :project -> %{"project_id" => ctx.project.id, "check_in_id" => ctx.check_in.id, "comment_id" => comment.id}
        :goal -> %{"goal_id" => ctx.goal.id, "goal_check_in_id" => ctx.check_in.id, "comment_id" => comment.id}
      end

    activity = activity_fixture(author_id: ctx.creator.id, action: "#{ctx.check_in_type}_check_in_commented", content: content)

    notification_fixture(
      activity_id: activity.id,
      person_id: ctx.creator.id,
      email_batch_id: ctx.batch.id,
      email_sent: false,
      email_sent_at: nil
    )
  end

  defp check_in_notification(ctx, check_in) do
    activity = activity_fixture(author_id: check_in.author_id, action: "goal_check_in", content: %{"update_id" => check_in.id})

    notification_fixture(
      activity_id: activity.id,
      person_id: ctx.creator.id,
      email_batch_id: ctx.batch.id,
      email_sent: false,
      email_sent_at: nil
    )
  end

  defp task_adding_notification(ctx, task) do
    activity =
      activity_fixture(
        author_id: ctx.creator.id,
        action: "task_adding",
        content: %{"task_id" => task.id}
      )

    notification_fixture(
      activity_id: activity.id,
      person_id: ctx.creator.id,
      email_batch_id: ctx.batch.id,
      email_sent: false,
      email_sent_at: nil
    )
  end

  defp project_created_notification(ctx) do
    activity = activity_fixture(author_id: ctx.creator.id, action: "project_created", content: %{"project_id" => ctx.project.id})

    notification_fixture(
      activity_id: activity.id,
      person_id: ctx.creator.id,
      email_batch_id: ctx.batch.id,
      email_sent: false,
      email_sent_at: nil
    )
  end

  test "marks an empty batch as skipped", ctx do
    assert :ok = BufferedEmailWorker.perform(%{args: %{"email_batch_id" => ctx.batch.id}})

    batch = Notifications.get_email_batch!(ctx.batch.id)

    assert batch.status == :skipped
    assert is_nil(batch.sent_at)
  end
  defp flush_emails do
    receive do
      {:email, _} -> flush_emails()
      {:emails, _} -> flush_emails()
    after
      0 -> :ok
    end
  end
end
