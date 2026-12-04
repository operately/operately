defmodule OperatelyWeb.Api.Projects.DiscussionsTest do
  alias Operately.Access.Binding
  alias Operately.Messages.Message
  alias Operately.Support.Api.UnpublishedDiscussions
  alias Operately.Support.RichText
  alias Operately.Notifications.SubscriptionList

  use OperatelyWeb.TurboCase
  use Operately.Support.Notifications

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:marketing)
    |> Factory.add_project(:project, :marketing)
  end

  describe "get project discussion" do
    test "it requires authentication", ctx do
      assert {401, _} = query(ctx.conn, [:projects, :get_discussion], %{})
    end

    test "it requires an id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = query(ctx.conn, [:projects, :get_discussion], %{})
      assert res.message == "Missing required fields: id"
    end

    test "it returns 404 if the discussion does not exist", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      discussion_id = Ecto.UUID.generate() |> Operately.ShortUuid.encode!()
      assert {404, res} = query(ctx.conn, [:projects, :get_discussion], %{id: discussion_id})
      assert res.message == "Discussion not found"
    end

    test "it returns the discussion", ctx do
      ctx = Factory.log_in_person(ctx, :creator)
      ctx = Factory.add_project_discussion(ctx, :discussion, :project)

      id = Paths.comment_thread_id(ctx.discussion)

      assert {200, res} = query(ctx.conn, [:projects, :get_discussion], %{id: id})
      assert res.discussion.id == id
      assert res.discussion.permissions.can_edit
    end

    test "project reads and updates exclude space messages", ctx do
      ctx = ctx |> Factory.log_in_person(:creator) |> Factory.add_project_discussion(:discussion, :project)
      ctx = ctx |> Factory.add_messages_board(:board, :marketing) |> Factory.add_message(:space_post, :board)

      assert {404, _} = query(ctx.conn, [:projects, :get_discussion], %{id: Paths.message_id(ctx.space_post)})

      assert {404, _} = mutation(ctx.conn, [:projects, :update_discussion], %{id: Paths.message_id(ctx.space_post), title: "Edited", message: RichText.rich_text("Edited", :as_string)})

      assert {200, %{discussions: [discussion]}} = query(ctx.conn, [:projects, :list_discussions], %{project_id: Paths.project_id(ctx.project)})
      assert discussion.id == Paths.comment_thread_id(ctx.discussion)
    end

    test "a space member cannot open or edit a discussion in a private project", ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:viewer, :marketing)
        |> Factory.add_project(:private_project, :marketing, company_access_level: Binding.no_access(), space_access_level: Binding.no_access())
        |> Factory.add_project_discussion(:discussion, :private_project)
        |> Factory.log_in_person(:viewer)

      id = Paths.comment_thread_id(ctx.discussion)
      assert {404, _} = query(ctx.conn, [:projects, :get_discussion], %{id: id})
      assert {404, _} = mutation(ctx.conn, [:projects, :update_discussion], %{id: id, title: "Edited", message: RichText.rich_text("Edited", :as_string)})

      for type <- ["message", "comment_thread"] do
        assert {404, _} = query(ctx.conn, [:notifications, :is_subscribed], %{resource_type: type, resource_id: id})
        assert {404, _} = mutation(ctx.conn, [:notifications, :subscribe], %{type: type, subscription_list_id: Operately.ShortUuid.encode!(ctx.discussion.subscription_list_id)})
      end
    end

    test "include space", ctx do
      ctx = Factory.log_in_person(ctx, :creator)
      ctx = Factory.add_project_discussion(ctx, :discussion, :project)

      id = Paths.comment_thread_id(ctx.discussion)

      assert {200, res} = query(ctx.conn, [:projects, :get_discussion], %{id: id, include_space: true})
      assert res.discussion.space.id == Paths.space_id(ctx.marketing)
      assert res.discussion.project.id == Paths.project_id(ctx.project)
    end

    test "include space returns nil when person cannot access the space", ctx do
      ctx = Factory.add_project_contributor(ctx, :contributor, :project, :as_person)
      ctx = Factory.add_project_discussion(ctx, :discussion, :project)
      ctx = Factory.log_in_person(ctx, :contributor)

      id = Paths.comment_thread_id(ctx.discussion)

      assert {200, res} = query(ctx.conn, [:projects, :get_discussion], %{id: id, include_space: true})
      assert res.discussion.space == nil
    end

    test "include potential subscribers with a suspended contributor", ctx do
      ctx = Factory.log_in_person(ctx, :creator)
      ctx = Factory.add_project_contributor(ctx, :suspended_contributor, :project, :as_person)
      ctx = Factory.suspend_company_member(ctx, :suspended_contributor)
      ctx = Factory.add_project_discussion(ctx, :discussion, :project)

      id = Paths.comment_thread_id(ctx.discussion)

      assert {200, res} = query(ctx.conn, [:projects, :get_discussion], %{
        id: id,
        include_project: true,
        include_potential_subscribers: true,
        include_subscriptions_list: true,
        include_permissions: true,
      })
      assert res.discussion.subscription_list.parent_type == "message"
    end
  end

  describe "list project discussions" do
    test "it requires authentication", ctx do
      assert {401, _} = query(ctx.conn, [:projects, :list_discussions], %{})
    end

    test "it requires a project_id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = query(ctx.conn, [:projects, :list_discussions], %{})
      assert res.message == "Missing required fields: project_id"
    end

    test "it returns 404 if the project does not exist", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      project_id = Ecto.UUID.generate() |> Operately.ShortUuid.encode!()
      assert {404, res} = query(ctx.conn, [:projects, :list_discussions], %{project_id: project_id})
      assert res.message == "Project not found"
    end

    test "orders discussions by publication time, using creation time for drafts", ctx do
      ctx =
        ctx
        |> Factory.log_in_person(:creator)
        |> Factory.add_project_discussion(:published_later, :project)
        |> Factory.add_project_discussion(:posted_immediately, :project)
        |> Factory.add_project_discussion(:draft, :project, post_as_draft: true)

      set_discussion_times(ctx.published_later, ~N[2024-01-01 12:00:00], ~U[2024-01-04 12:00:00Z])
      set_discussion_times(ctx.posted_immediately, ~N[2024-01-02 12:00:00], ~U[2024-01-02 12:00:00Z])
      set_discussion_times(ctx.draft, ~N[2024-01-03 12:00:00], nil)

      inputs = %{project_id: Paths.project_id(ctx.project), include_my_drafts: true}
      assert {200, res} = query(ctx.conn, [:projects, :list_discussions], inputs)
      assert Enum.map(res.discussions, & &1.id) == Enum.map([ctx.published_later, ctx.draft, ctx.posted_immediately], &Paths.message_id/1)
    end

    test "it returns empty list when no discussions exist", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {200, res} = query(ctx.conn, [:projects, :list_discussions], %{project_id: Paths.project_id(ctx.project)})
      assert res.discussions == []
    end
  end

  describe "unpublished project discussions" do
    setup ctx do
      ctx =
        ctx
        |> Factory.add_space_member(:author, :marketing)
        |> Factory.add_project(:private_project, :marketing, company_access_level: Binding.no_access(), space_access_level: Binding.no_access())
        |> Factory.add_project_discussion(:published, :private_project)

      UnpublishedDiscussions.setup(ctx, :project_id, ctx.private_project)
    end

    test "get requires authorship and current project access", ctx do
      UnpublishedDiscussions.assert_get_access(ctx, :projects)
    end

    test "another editor cannot change, publish, or discard a draft", ctx do
      UnpublishedDiscussions.assert_other_editor_cannot_write(ctx, :projects, :id)
    end

    test "lists include only the reader's unpublished discussions on request", ctx do
      UnpublishedDiscussions.assert_list_access(ctx, :projects, %{project_id: Paths.project_id(ctx.private_project)}, ctx.published)
    end
  end

  describe "create project discussion" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:projects, :create_discussion], %{})
    end

    test "it requires project_id, title, and body", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:projects, :create_discussion], %{})
      assert res.message == "Missing required fields: project_id, title, message"
    end

    test "it returns 404 if the project does not exist", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      inputs = %{
        project_id: Paths.project_id(%{id: Ecto.UUID.generate(), name: "Nonexistent Project"}),
        title: "Test Discussion",
        message: RichText.rich_text("Hello", :as_string)
      }

      assert {404, res} = mutation(ctx.conn, [:projects, :create_discussion], inputs)
      assert res.message == "Project not found"
    end

    test "it creates a project discussion", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      inputs = %{
        project_id: Paths.project_id(ctx.project),
        title: "Test Discussion",
        message: RichText.rich_text("Hello", :as_string)
      }

      assert {200, res} = mutation(ctx.conn, [:projects, :create_discussion], inputs)
      assert res.discussion.title == "Test Discussion"
      assert res.discussion.body == RichText.rich_text("Hello", :as_string)
    end

    test "it creates an activity when a discussion is created", ctx do
      ctx = Factory.log_in_person(ctx, :creator)
      action = "project_discussion_submitted"
      before_count = count_activities(ctx.project.id, action)

      inputs = %{
        project_id: Paths.project_id(ctx.project),
        title: "Discussion Activity Test",
        message: RichText.rich_text("Hello", :as_string)
      }

      assert {200, res} = mutation(ctx.conn, [:projects, :create_discussion], inputs)

      after_count = count_activities(ctx.project.id, action)
      assert after_count == before_count + 1

      activity = get_activity(ctx.project.id, action)
      assert activity.content["project_id"] == ctx.project.id

      {_, discussion_id} = OperatelyWeb.Api.Helpers.decode_id(res.discussion.id)
      assert activity.content["discussion_id"] == discussion_id
      assert is_nil(activity.comment_thread_id)
    end

    test "it notifies subscribers when a discussion is created", ctx do
      ctx =
        ctx
        |> Factory.add_project_contributor(:subscriber, :project, :as_person)
        |> Factory.log_in_person(:creator)

      action = "project_discussion_submitted"
      assert notifications_count(action: action) == 0

      inputs = %{
        project_id: Paths.project_id(ctx.project),
        title: "Notify Discussion",
        message: RichText.rich_text("Ping", :as_string),
        subscriber_ids: [Paths.person_id(ctx.subscriber)]
      }

      assert {200, _} = mutation(ctx.conn, [:projects, :create_discussion], inputs)
      activity = get_activity(ctx.project.id, action)
      notifications = fetch_notifications(activity.id, action: action)

      refute notifications == []
      assert Enum.any?(notifications, &(&1.person_id == ctx.subscriber.id))
    end

    test "uses defaults for omitted optional inputs", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      inputs = %{
        project_id: Paths.project_id(ctx.project),
        title: "Default Discussion",
        message: RichText.rich_text("Hello", :as_string)
      }

      assert {200, res} = mutation(ctx.conn, [:projects, :create_discussion], inputs)
      assert res.discussion.title == "Default Discussion"

      {:ok, discussion_id} = OperatelyWeb.Api.Helpers.decode_id(res.discussion.id)
      discussion = Repo.get!(Message, discussion_id)
      {:ok, list} = SubscriptionList.get(:system, parent_id: discussion.id, opts: [preload: :subscriptions])

      assert discussion.project_id == ctx.project.id
      assert discussion.state == :published
      assert list.parent_type == :message
      refute list.send_to_everyone
      assert length(list.subscriptions) == 1
      assert hd(list.subscriptions).person_id == ctx.creator.id
    end
  end

  describe "update project discussion" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:projects, :update_discussion], %{})
    end

    test "it requires a discussion id", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      assert {400, res} = mutation(ctx.conn, [:projects, :update_discussion], %{})
      assert res.message == "Missing required fields: id"
    end

    test "it returns 404 if the discussion does not exist", ctx do
      ctx = Factory.log_in_person(ctx, :creator)

      discussion_id = Ecto.UUID.generate() |> Operately.ShortUuid.encode!()

      inputs = %{
        id: discussion_id,
        title: "Updated Discussion",
        message: RichText.rich_text("Updated content", :as_string)
      }

      assert {404, res} = mutation(ctx.conn, [:projects, :update_discussion], inputs)
      assert res.message == "Discussion not found"
    end

    test "schedules, reschedules, returns to draft, and publishes without resending content", ctx do
      ctx = Factory.log_in_person(ctx, :creator)
      body = RichText.rich_text("Original", :as_string)
      attrs = %{project_id: Paths.project_id(ctx.project), title: "Draft", message: body, post_as_draft: true}
      assert {200, %{discussion: %{state: "draft", id: id}}} = mutation(ctx.conn, [:projects, :create_discussion], attrs)

      for days <- [1, 2] do
        time = Operately.Time.days_from_now(days) |> DateTime.truncate(:second) |> DateTime.to_iso8601()
        assert {200, %{discussion: scheduled}} = mutation(ctx.conn, [:projects, :update_discussion], %{id: id, scheduled_at: time})
        assert %{id: ^id, state: "scheduled", scheduled_at: ^time, body: ^body} = scheduled
      end

      assert {200, %{discussion: %{state: "draft", scheduled_at: nil}}} = mutation(ctx.conn, [:projects, :update_discussion], %{id: id, state: "draft"})
      assert {200, %{discussion: %{id: ^id, state: "published", body: ^body}}} = mutation(ctx.conn, [:projects, :update_discussion], %{id: id, state: "published"})
    end

    test "it updates the discussion", ctx do
      ctx = Factory.log_in_person(ctx, :creator)
      ctx = Factory.add_project_discussion(ctx, :discussion, :project)

      inputs = %{
        id: Paths.comment_thread_id(ctx.discussion),
        title: "Updated Discussion Title",
        message: RichText.rich_text("Updated content", :as_string)
      }

      assert {200, res} = mutation(ctx.conn, [:projects, :update_discussion], inputs)
      assert res.discussion.title == "Updated Discussion Title"

      # Verify the discussion was updated in the database
      discussion = Repo.get!(Message, ctx.discussion.id)
      assert discussion.title == "Updated Discussion Title"
      assert discussion.body == RichText.rich_text("Updated content")
    end

    test "it updates a published discussion after its author is removed", ctx do
      ctx = ctx |> Factory.add_company_member(:author, has_open_invitation: true) |> Factory.log_in_person(:creator)
      discussion = Operately.MessagesFixtures.message_fixture(ctx.author.id, nil, project_id: ctx.project.id)
      assert {:ok, _} = Operately.Operations.CompanyMemberRemoving.run(ctx.creator, ctx.author)

      new_body = RichText.rich_text("Updated content")
      inputs = %{id: Paths.comment_thread_id(discussion), title: "Updated title", message: Jason.encode!(new_body)}

      assert {200, _} = mutation(ctx.conn, [:projects, :update_discussion], inputs)
      assert %{author_id: nil, title: "Updated title", body: ^new_body} = Repo.reload!(discussion)
    end
  end

  import Ecto.Query, only: [from: 2]

  defp count_activities(project_id, action) do
    from(a in Operately.Activities.Activity,
      where: a.action == ^action and a.content["project_id"] == ^project_id
    )
    |> Repo.aggregate(:count)
  end

  defp get_activity(project_id, action) do
    from(a in Operately.Activities.Activity,
      where: a.action == ^action and a.content["project_id"] == ^project_id,
      order_by: [desc: a.inserted_at],
      limit: 1
    )
    |> Repo.one()
  end

  defp set_discussion_times(discussion, inserted_at, published_at) do
    Repo.update_all(
      from(m in Message, where: m.id == ^discussion.id),
      set: [inserted_at: inserted_at, published_at: published_at]
    )
  end
end
