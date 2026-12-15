defmodule OperatelyWeb.Api.Comments.CreateTest do
  use OperatelyWeb.TurboCase

  import Ecto.Query, only: [from: 2]
  import Operately.PeopleFixtures
  import Operately.GroupsFixtures
  import Operately.ProjectsFixtures
  import Operately.GoalsFixtures
  import Operately.CommentsFixtures
  import Operately.MessagesFixtures
  import Operately.ResourceHubsFixtures
  import Operately.KpisFixtures

  alias Operately.{Notifications, Updates}
  alias Operately.Notifications.SubscriptionList
  alias Operately.Activities.Activity
  alias Operately.Access.Binding
  alias Operately.Support.RichText

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:comments, :create], %{})
    end
  end

  describe "permissions" do
    @project_table [
      %{company: :no_access, space: :no_access, project: :no_access, expected: 404},
      %{company: :no_access, space: :no_access, project: :view_access, expected: 403},
      %{company: :no_access, space: :no_access, project: :comment_access, expected: 200},
      %{company: :no_access, space: :no_access, project: :edit_access, expected: 200},
      %{company: :no_access, space: :no_access, project: :full_access, expected: 200},
      %{company: :no_access, space: :view_access, project: :no_access, expected: 403},
      %{company: :no_access, space: :comment_access, project: :no_access, expected: 200},
      %{company: :no_access, space: :edit_access, project: :no_access, expected: 200},
      %{company: :no_access, space: :full_access, project: :no_access, expected: 200},
      %{company: :view_access, space: :no_access, project: :no_access, expected: 403},
      %{company: :comment_access, space: :no_access, project: :no_access, expected: 200},
      %{company: :edit_access, space: :no_access, project: :no_access, expected: 200},
      %{company: :full_access, space: :no_access, project: :no_access, expected: 200}
    ]

    @goal_table [
      %{company: :no_access, space: :no_access, goal: :no_access, expected: 404},
      %{company: :no_access, space: :no_access, goal: :champion, expected: 200},
      %{company: :no_access, space: :no_access, goal: :reviewer, expected: 200},
      %{company: :no_access, space: :view_access, goal: :no_access, expected: 403},
      %{company: :no_access, space: :comment_access, goal: :no_access, expected: 200},
      %{company: :no_access, space: :edit_access, goal: :no_access, expected: 200},
      %{company: :no_access, space: :full_access, goal: :no_access, expected: 200},
      %{company: :view_access, space: :no_access, goal: :no_access, expected: 403},
      %{company: :comment_access, space: :no_access, goal: :no_access, expected: 200},
      %{company: :edit_access, space: :no_access, goal: :no_access, expected: 200},
      %{company: :full_access, space: :no_access, goal: :no_access, expected: 200}
    ]

    @space_table [
      %{company: :no_access, space: :no_access, expected: 404},
      %{company: :no_access, space: :view_access, expected: 403},
      %{company: :no_access, space: :comment_access, expected: 200},
      %{company: :no_access, space: :edit_access, expected: 200},
      %{company: :no_access, space: :full_access, expected: 200},
      %{company: :view_access, space: :no_access, expected: 403},
      %{company: :comment_access, space: :no_access, expected: 200},
      %{company: :edit_access, space: :no_access, expected: 200},
      %{company: :full_access, space: :no_access, expected: 200}
    ]

    setup ctx do
      ctx = register_and_log_in_account(ctx)
      creator = person_fixture(%{company_id: ctx.company.id})
      Map.merge(ctx, %{creator: creator})
    end

    tabletest @project_table do
      test "project check-in - if caller has levels company=#{@test.company}, space=#{@test.space}, project=#{@test.project} on the project, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx)
        project = create_project(ctx, space, @test.company, @test.space, @test.project)
        check_in = create_check_in(ctx.creator, project)

        assert {code, res} =
                 mutation(ctx.conn, [:comments, :create], %{
                   entity_id: Paths.project_check_in_id(check_in),
                   entity_type: "project_check_in",
                   content: RichText.rich_text("Content", :as_string)
                 })

        assert code == @test.expected

        case @test.expected do
          200 -> assert count_comments(check_in.id, :project_check_in) == 1
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "The requested resource was not found"
        end
      end
    end

    tabletest @space_table do
      test "space task - if caller has levels company=#{@test.company}, space=#{@test.space} on the space, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx, @test.company, @test.space)

        task =
          Operately.TasksFixtures.task_fixture(%{
            creator_id: ctx.creator.id,
            space_id: space.id,
            project_id: nil,
            milestone_id: nil
          })

        assert {code, res} =
                 mutation(ctx.conn, [:comments, :create], %{
                   entity_id: Paths.task_id(task),
                   entity_type: "space_task",
                   content: RichText.rich_text("Content", :as_string)
                 })

        assert code == @test.expected

        case @test.expected do
          200 -> assert count_comments(task.id, :space_task) == 1
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "The requested resource was not found"
        end
      end
    end

    tabletest @space_table do
      test "kpi entry - if caller has levels company=#{@test.company}, space=#{@test.space} on the space, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx, @test.company, @test.space)
        kpi = kpi_fixture(ctx.creator, space_id: space.id)
        entry = kpi_entry_fixture(ctx.creator, kpi)

        assert {code, res} =
                 mutation(ctx.conn, [:comments, :create], %{
                   entity_id: Paths.kpi_entry_id(entry),
                   entity_type: "kpi_entry",
                   content: RichText.rich_text("Content", :as_string)
                 })

        assert code == @test.expected

        case @test.expected do
          200 -> assert count_comments(entry.id, :kpi_entry) == 1
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "The requested resource was not found"
        end
      end
    end

    tabletest @project_table do
      test "project retrospective - if caller has levels company=#{@test.company}, space=#{@test.space}, project=#{@test.project} on the project, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx)
        project = create_project(ctx, space, @test.company, @test.space, @test.project)
        retrospective = retrospective_fixture(%{project_id: project.id, author_id: ctx.creator.id})

        assert {code, res} =
                 mutation(ctx.conn, [:comments, :create], %{
                   entity_id: Paths.project_retrospective_id(retrospective),
                   entity_type: "project_retrospective",
                   content: RichText.rich_text("Content", :as_string)
                 })

        assert code == @test.expected

        case @test.expected do
          200 -> assert count_comments(retrospective.id, :project_retrospective) == 1
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "The requested resource was not found"
        end
      end
    end

    tabletest @project_table do
      test "project task - if caller has levels company=#{@test.company}, space=#{@test.space}, project=#{@test.project} on the project, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx)
        project = create_project(ctx, space, @test.company, @test.space, @test.project)
        task = create_task(ctx.creator, project)

        assert {code, res} = mutation(ctx.conn, [:comments, :create], %{
          entity_id: Paths.task_id(task),
          entity_type: "project_task",
          content: RichText.rich_text("Content", :as_string)
        })

        assert code == @test.expected

        case @test.expected do
          200 -> assert count_comments(task.id, :project_task) == 1
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "The requested resource was not found"
        end
      end
    end

    tabletest @space_table do
      test "resource hub document - if caller has levels company=#{@test.company}, space=#{@test.space}, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx, @test.company, @test.space)
        resource_hub = resource_hub_fixture(ctx.creator, space)
        doc = document_fixture(resource_hub.id, ctx.creator.id)

        assert {code, res} =
                 mutation(ctx.conn, [:comments, :create], %{
                   entity_id: Paths.document_id(doc),
                   entity_type: "resource_hub_document",
                   content: RichText.rich_text("Content", :as_string)
                 })

        assert code == @test.expected

        case @test.expected do
          200 -> assert count_comments(doc.id, :resource_hub_document) == 1
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "The requested resource was not found"
        end
      end
    end

    tabletest @space_table do
      test "resource hub file - if caller has levels company=#{@test.company}, space=#{@test.space}, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx, @test.company, @test.space)
        resource_hub = resource_hub_fixture(ctx.creator, space)
        file = file_fixture(resource_hub, ctx.creator)

        assert {code, res} =
                 mutation(ctx.conn, [:comments, :create], %{
                   entity_id: Paths.file_id(file),
                   entity_type: "resource_hub_file",
                   content: RichText.rich_text("Content", :as_string)
                 })

        assert code == @test.expected

        case @test.expected do
          200 -> assert count_comments(file.id, :resource_hub_file) == 1
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "The requested resource was not found"
        end
      end
    end

    tabletest @space_table do
      test "resource hub link - if caller has levels company=#{@test.company}, space=#{@test.space}, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx, @test.company, @test.space)
        resource_hub = resource_hub_fixture(ctx.creator, space)
        link = link_fixture(resource_hub, ctx.creator)

        assert {code, res} =
                 mutation(ctx.conn, [:comments, :create], %{
                   entity_id: Paths.link_id(link),
                   entity_type: "resource_hub_link",
                   content: RichText.rich_text("Content", :as_string)
                 })

        assert code == @test.expected

        case @test.expected do
          200 -> assert count_comments(link.id, :resource_hub_link) == 1
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "The requested resource was not found"
        end
      end
    end

    tabletest @goal_table do
      test "if caller has levels company=#{@test.company}, space=#{@test.space}, goal=#{@test.goal} on the comment thread, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx)
        goal = create_goal(ctx, space, @test.company, @test.space, @test.goal)
        thread = create_comment_thread(goal)

        assert {code, res} =
                 mutation(ctx.conn, [:comments, :create], %{
                   entity_id: Paths.comment_thread_id(thread),
                   entity_type: "comment_thread",
                   content: RichText.rich_text("Content", :as_string)
                 })

        assert code == @test.expected

        case @test.expected do
          200 -> assert count_comments(thread.id, :comment_thread) == 1
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "The requested resource was not found"
        end
      end
    end

    tabletest @goal_table do
      test "if caller has levels company=#{@test.company}, space=#{@test.space}, goal=#{@test.goal} on the goal, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx)
        goal = create_goal(ctx, space, @test.company, @test.space, @test.goal)
        update = create_goal_update(ctx, goal)

        assert {code, res} =
                 mutation(ctx.conn, [:comments, :create], %{
                   entity_id: Paths.goal_update_id(update),
                   entity_type: "goal_update",
                   content: RichText.rich_text("Content", :as_string)
                 })

        assert code == @test.expected

        case @test.expected do
          200 -> assert count_comments(update.id, :goal_update) == 1
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "The requested resource was not found"
        end
      end
    end

    tabletest @space_table do
      test "if caller has levels company=#{@test.company}, space=#{@test.space} on the space, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx, @test.company, @test.space)
        board = messages_board_fixture(space.id)
        message = message_fixture(ctx.creator.id, board.id)

        assert {code, res} =
                 mutation(ctx.conn, [:comments, :create], %{
                   entity_id: Paths.message_id(message),
                   entity_type: "message",
                   content: RichText.rich_text("Content", :as_string)
                 })

        assert code == @test.expected

        case @test.expected do
          200 -> assert count_comments(message.id, :message) == 1
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "The requested resource was not found"
        end
      end
    end

    tabletest @project_table do
      test "milestone - if caller has levels company=#{@test.company}, space=#{@test.space}, project=#{@test.project} on the project, then expect code=#{@test.expected}", ctx do
        space = create_space(ctx)
        project = create_project(ctx, space, @test.company, @test.space, @test.project)
        milestone = create_milestone(ctx.creator, project)

        assert {code, res} =
                 mutation(ctx.conn, [:comments, :create], %{
                   entity_id: Paths.milestone_id(milestone),
                   entity_type: "milestone",
                   content: RichText.rich_text("Content", :as_string)
                 })

        assert code == @test.expected

        case @test.expected do
          200 -> assert count_milestone_comments(milestone.id) == 1
          403 -> assert res.message == "You don't have permission to perform this action"
          404 -> assert res.message == "The requested resource was not found"
        end
      end
    end
  end

  describe "create_comment functionality" do
    setup ctx do
      ctx = register_and_log_in_account(ctx)
      project = project_fixture(%{company_id: ctx.company.id, creator_id: ctx.person.id, group_id: ctx.company.company_space_id})
      check_in = create_check_in(ctx.person, project)

      Map.merge(ctx, %{check_in: check_in})
    end

    test "creates comment", ctx do
      assert count_comments(ctx.check_in.id, :project_check_in) == 0

      assert {200, res} =
               mutation(ctx.conn, [:comments, :create], %{
                 entity_id: Paths.project_check_in_id(ctx.check_in),
                 entity_type: "project_check_in",
                 content: RichText.rich_text("Content", :as_string)
               })

      assert count_comments(ctx.check_in.id, :project_check_in) == 1

      comment = hd(Updates.list_comments(ctx.check_in.id, :project_check_in))
      assert res.comment == Serializer.serialize(comment, level: :essential)
    end

    test "updates subscriptions list", ctx do
      people =
        Enum.map(1..3, fn _ ->
          person_fixture(%{company_id: ctx.company.id})
        end)

      content = RichText.rich_text(mentioned_people: people)

      {:ok, list} =
        SubscriptionList.get(:system, parent_id: ctx.check_in.id, opts: [ preload: :subscriptions ])

      assert list.subscriptions == []

      assert {200, _} =
               mutation(ctx.conn, [:comments, :create], %{
                 entity_id: Paths.project_check_in_id(ctx.check_in),
                 entity_type: "project_check_in",
                 content: content
               })

      {:ok, list} =
        SubscriptionList.get(:system, parent_id: ctx.check_in.id, opts: [ preload: :subscriptions ])

      # 3 mentioned people + creator's subscription
      assert length(list.subscriptions) == 4

      Enum.each(people, fn p ->
        assert Enum.find(list.subscriptions, &(&1.person_id == p.id))
      end)
    end

    test "doesn't create repeated subscriptions", ctx do
      another_person = person_fixture(%{company_id: ctx.company.id})
      {:ok, list} = SubscriptionList.get(:system, parent_id: ctx.check_in.id)

      Notifications.create_subscription(%{
        subscription_list_id: list.id,
        person_id: ctx.person.id,
        type: :joined
      })

      subscriptions = Notifications.list_subscriptions(list)

      assert length(subscriptions) == 1
      assert hd(subscriptions).person_id == ctx.person.id

      assert {200, _} =
               mutation(ctx.conn, [:comments, :create], %{
                 entity_id: Paths.project_check_in_id(ctx.check_in),
                 entity_type: "project_check_in",
                 content: RichText.rich_text(mentioned_people: [ctx.person, another_person])
               })

      subscriptions = Notifications.list_subscriptions(list)

      assert length(subscriptions) == 2
      assert Enum.find(subscriptions, &(&1.person_id == another_person.id))
      assert Enum.find(subscriptions, &(&1.person_id == ctx.person.id))
    end
  end

  describe "milestone comment functionality" do
    setup ctx do
      ctx = register_and_log_in_account(ctx)
      project = project_fixture(%{company_id: ctx.company.id, creator_id: ctx.person.id, group_id: ctx.company.company_space_id})
      milestone = create_milestone(ctx.person, project)

      Map.merge(ctx, %{project: project, milestone: milestone})
    end

    test "rejects an unavailable attachment without posting the milestone comment", ctx do
      node = %{"type" => "blob", "attrs" => %{"id" => Ecto.UUID.generate()}}
      inputs = %{entity_id: Paths.milestone_id(ctx.milestone), entity_type: "milestone", content: Jason.encode!(%{"type" => "doc", "content" => [node]})}
      assert {400, _} = mutation(ctx.conn, [:comments, :create], inputs)
      assert count_milestone_comments(ctx.milestone.id) == 0
    end

    test "creates milestone comment with action 'none'", ctx do
      assert count_milestone_comments(ctx.milestone.id) == 0

      assert {200, res} =
               mutation(ctx.conn, [:comments, :create], %{
                 entity_id: Paths.milestone_id(ctx.milestone),
                 entity_type: "milestone",
                 content: RichText.rich_text("Great progress!", :as_string)
               })

      assert count_milestone_comments(ctx.milestone.id) == 1

      milestone_comment = hd(Operately.Repo.all(Operately.Comments.MilestoneComment))
      assert milestone_comment.action == :none
      assert milestone_comment.milestone_id == ctx.milestone.id
      assert res.comment
    end

    test "updates subscriptions list with mentioned people", ctx do
      people =
        Enum.map(1..3, fn _ ->
          person_fixture(%{company_id: ctx.company.id})
        end)

      content = RichText.rich_text(mentioned_people: people)

      {:ok, list} =
        SubscriptionList.get(:system, parent_id: ctx.milestone.id, opts: [preload: :subscriptions])

      assert length(list.subscriptions) == 0

      assert {200, _} =
               mutation(ctx.conn, [:comments, :create], %{
                 entity_id: Paths.milestone_id(ctx.milestone),
                 entity_type: "milestone",
                 content: content
               })

      {:ok, list} =
        SubscriptionList.get(:system, parent_id: ctx.milestone.id, opts: [preload: :subscriptions])

      assert length(list.subscriptions) ==  4

      Enum.each(people, fn p ->
        assert Enum.find(list.subscriptions, &(&1.person_id == p.id))
      end)
    end

    test "creates activity for milestone comment", ctx do
      assert {200, _} =
               mutation(ctx.conn, [:comments, :create], %{
                 entity_id: Paths.milestone_id(ctx.milestone),
                 entity_type: "milestone",
                 content: RichText.rich_text("Comment content", :as_string)
               })

      activity =
        from(a in Activity,
          where: a.action == "project_milestone_commented",
          order_by: [desc: a.inserted_at],
          limit: 1
        )
        |> Repo.one!()

      assert activity.author_id == ctx.person.id
      assert activity.content["milestone_id"] == ctx.milestone.id
    end

    test "doesn't create repeated subscriptions for milestone comments", ctx do
      mentioned_person = person_fixture(%{company_id: ctx.company.id})
      content = RichText.rich_text(mentioned_people: [mentioned_person])

      assert {200, _} =
               mutation(ctx.conn, [:comments, :create], %{
                 entity_id: Paths.milestone_id(ctx.milestone),
                 entity_type: "milestone",
                 content: content
               })

      assert {200, _} =
               mutation(ctx.conn, [:comments, :create], %{
                 entity_id: Paths.milestone_id(ctx.milestone),
                 entity_type: "milestone",
                 content: content
               })

      milestone = Repo.reload(ctx.milestone)

      assert subscription_count(milestone.subscription_list_id, ctx.person.id) == 1
      assert subscription_count(milestone.subscription_list_id, mentioned_person.id) == 1
    end
  end

  test "project discussion replies use project access and record their activity in the project", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_space_member(:member, :space)
      |> Factory.add_project(:project, :space, company_access_level: Binding.no_access(), space_access_level: Binding.no_access())
      |> Factory.add_project_discussion(:discussion, :project)
      |> Factory.log_in_person(:member)

    inputs = %{entity_id: Paths.message_id(ctx.discussion), entity_type: "message", content: RichText.rich_text("Reply", :as_string)}
    assert {404, _} = mutation(ctx.conn, [:comments, :create], inputs)
    Factory.edit_project_space_members_access(ctx, :project, :view_access)
    assert {403, _} = mutation(ctx.conn, [:comments, :create], inputs)
    Factory.edit_project_space_members_access(ctx, :project, :comment_access)
    assert {200, %{comment: reply}} = mutation(ctx.conn, [:comments, :create], inputs)

    comment = Repo.get_by!(Updates.Comment, entity_id: ctx.discussion.id, entity_type: :message)
    assert reply.id == Paths.comment_id(comment)
    activity = Repo.get_by!(Activity, action: "discussion_comment_submitted")
    assert activity.access_context_id == Operately.Access.get_context!(project_id: ctx.project.id).id
    assert activity.content["project_id"] == ctx.project.id
    assert activity.content["space_id"] == ctx.space.id
    assert activity.content["comment_id"] == comment.id
    assert activity.content["discussion_id"] == ctx.discussion.id
  end

  test "the public project discussion type rejects drafts and space messages", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.add_messages_board(:board, :space)
      |> Factory.add_message(:space_post, :board)
      |> Factory.log_in_person(:creator)

    draft = message_fixture(ctx.creator.id, nil, project_id: ctx.project.id, state: :draft)
    for {type, message} <- [{"project_discussion", ctx.space_post}, {"project_discussion", draft}, {"message", draft}] do
      inputs = %{entity_id: Paths.message_id(message), entity_type: type, content: RichText.rich_text("Reply", :as_string)}
      assert {404, _} = mutation(ctx.conn, [:comments, :create], inputs)
    end
  end

  test "replies on a project pause still belong to its activity thread", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.pause_project(:project)
      |> Factory.log_in_person(:creator)

    activity = Repo.get_by!(Activity, action: "project_pausing")
    inputs = %{entity_id: activity.comment_thread_id, entity_type: "comment_thread"}

    create_inputs = Map.put(inputs, :content, RichText.rich_text("Reply", :as_string))
    for type <- ["message", "project_discussion"] do
      assert {404, _} = mutation(ctx.conn, [:comments, :create], %{create_inputs | entity_type: type})
    end

    assert {200, %{comment: reply}} = mutation(ctx.conn, [:comments, :create], create_inputs)
    comment = Repo.get_by!(Updates.Comment, entity_id: activity.comment_thread_id, entity_type: :comment_thread)
    assert reply.id == Paths.comment_id(comment)
    assert {200, %{comments: [listed]}} = query(ctx.conn, [:comments, :list], inputs)
    assert listed.id == reply.id
  end

  #
  # Helpers
  #

  defp create_space(ctx) do
    group_fixture(ctx.creator, %{company_id: ctx.company.id, company_permissions: Binding.no_access()})
  end

  defp create_space(ctx, company_members_level, space_members_level) do
    space =
      group_fixture(ctx.creator, %{
        company_id: ctx.company.id,
        company_permissions: Binding.from_atom(company_members_level)
      })

    if space_members_level != :no_access do
      {:ok, _} =
        Operately.Groups.add_members(ctx.creator, space.id, [
          %{
            id: ctx.person.id,
            access_level: Binding.from_atom(space_members_level)
          }
        ])
    end

    space
  end

  defp create_project(ctx, space, company_members_level, space_members_level, project_member_level) do
    project =
      project_fixture(%{
        company_id: ctx.company.id,
        creator_id: ctx.creator.id,
        group_id: space.id,
        company_access_level: Binding.from_atom(company_members_level),
        space_access_level: Binding.from_atom(space_members_level)
      })

    if space_members_level != :no_access do
      {:ok, _} =
        Operately.Groups.add_members(ctx.creator, space.id, [
          %{
            id: ctx.person.id,
            access_level: Binding.from_atom(space_members_level)
          }
        ])
    end

    if project_member_level != :no_access do
      {:ok, _} =
        Operately.Projects.create_contributor(ctx.creator, %{
          project_id: project.id,
          person_id: ctx.person.id,
          permissions: Binding.from_atom(project_member_level),
          responsibility: "some responsibility"
        })
    end

    project
  end

  defp create_check_in(author, project) do
    check_in_fixture(%{author_id: author.id, project_id: project.id})
  end

  defp create_task(creator, project) do
    Operately.TasksFixtures.task_fixture(%{creator_id: creator.id, project_id: project.id})
  end

  defp create_goal(ctx, space, company_members_level, space_members_level, goal_member_level) do
    attrs =
      case goal_member_level do
        :champion -> [champion_id: ctx.person.id]
        :reviewer -> [reviewer_id: ctx.person.id]
        _ -> []
      end

    goal =
      goal_fixture(
        ctx.creator,
        Enum.into(attrs, %{
          space_id: space.id,
          company_access_level: Binding.from_atom(company_members_level),
          space_access_level: Binding.from_atom(space_members_level)
        })
      )

    if space_members_level != :no_access do
      {:ok, _} =
        Operately.Groups.add_members(ctx.creator, space.id, [
          %{
            id: ctx.person.id,
            access_level: Binding.from_atom(space_members_level)
          }
        ])
    end

    goal
  end

  defp create_comment_thread(goal) do
    activity = from(a in Activity, where: a.action == "goal_created" and a.content["goal_id"] == ^goal.id) |> Repo.one!()
    thread = comment_thread_fixture(parent_id: activity.id)
    {:ok, _} = Operately.Repo.update(Operately.Activities.Activity.changeset(activity, %{comment_thread_id: thread.id}))

    thread
  end

  defp create_goal_update(ctx, goal) do
    goal_update_fixture(ctx.creator, goal)
  end

  defp create_milestone(creator, project) do
    milestone_fixture(%{project_id: project.id, creator_id: creator.id})
  end

  def count_comments(entity_id, entity_type) do
    query = from c in Operately.Updates.Comment, where: c.entity_id == ^entity_id and c.entity_type == ^entity_type

    Repo.aggregate(query, :count, :id)
  end

  def count_milestone_comments(milestone_id) do
    query = from mc in Operately.Comments.MilestoneComment, where: mc.milestone_id == ^milestone_id and mc.action == :none

    Repo.aggregate(query, :count, :id)
  end

  defp subscription_count(subscription_list_id, person_id) do
    query =
      from s in Operately.Notifications.Subscription,
        where: s.subscription_list_id == ^subscription_list_id and s.person_id == ^person_id

    Repo.aggregate(query, :count, :id)
  end
end
