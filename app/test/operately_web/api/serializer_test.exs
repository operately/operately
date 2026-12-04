defmodule OperatelyWeb.Api.SerializerTest do
  use Operately.DataCase
  alias OperatelyWeb.Api.Serializer
  alias OperatelyWeb.Api.Serializers.Activity, as: ActivitySerializer
  alias OperatelyWeb.Paths
  alias Operately.Support.Factory

  describe "date and time serialization" do
    test "it serializes naive date time as UTC" do
      {:ok, naive_datetime} = NaiveDateTime.new(2020, 1, 1, 12, 0, 0)

      assert Serializer.serialize(naive_datetime) == "2020-01-01T12:00:00Z"
    end

    test "it serializes DateTime with the timezone" do
      {:ok, datetime} = DateTime.new(~D[2020-01-01], ~T[12:00:00], "Etc/UTC")

      assert Serializer.serialize(datetime) == "2020-01-01T12:00:00Z"
    end
  end

  describe "__typename discriminator" do
    setup do
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_goal(:goal, :space)
      |> Factory.add_project(:project, :space, goal: :goal)
      |> Factory.add_resource_hub(:resource_hub, :space, :creator)
      |> Factory.add_folder(:folder, :resource_hub)
      |> Factory.preload(:project, [:group, :goal])
      |> Factory.preload(:folder, [:node])
      |> Factory.preload(:resource_hub, [:space])
    end

    test "tags core entities", ctx do
      project = Serializer.serialize(ctx.project, level: :essential)
      goal = Serializer.serialize(ctx.goal, level: :essential)
      person = Serializer.serialize(ctx.creator, level: :essential)
      space = Serializer.serialize(ctx.space, level: :essential)

      assert project.__typename == "project"
      assert goal.__typename == "goal"
      assert person.__typename == "person"
      assert space.__typename == "space"
    end

    test "person keeps domain type alongside __typename", ctx do
      person = Serializer.serialize(ctx.creator, level: :essential)

      assert person.__typename == "person"
      assert is_binary(person.type)
      assert person.type != "person"
    end

    test "distinguishes resource hub from folder", ctx do
      hub = Serializer.serialize(ctx.resource_hub, level: :essential)
      folder = Serializer.serialize(ctx.folder, level: :essential)

      assert hub.__typename == "resource_hub"
      assert folder.__typename == "resource_hub_folder"
    end

    test "tags nested associations", ctx do
      project = Serializer.serialize(ctx.project, level: :full)

      assert project.__typename == "project"
      assert project.goal.__typename == "goal"
      assert project.space.__typename == "space"
    end

    test "tags at both essential and full levels", ctx do
      essential = Serializer.serialize(ctx.project, level: :essential)
      full = Serializer.serialize(ctx.project, level: :full)

      assert essential.__typename == "project"
      assert full.__typename == "project"
    end

    test "tags permissions with module overrides", _ctx do
      permissions = Serializer.serialize(%Operately.Projects.Permissions{}, level: :essential)

      assert permissions.__typename == "project_permissions"
    end

    test "does not tag modules without for: registration" do
      kanban = Serializer.serialize(%Operately.Tasks.KanbanState{state: %{}}, level: :essential)

      refute Map.has_key?(kanban, :__typename)
    end
  end

  describe "activity content __typename" do
    setup do
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_goal(:goal, :space)
      |> Factory.add_project(:project, :space)
    end

    test "tags activity envelope and explicit serialize_content maps", ctx do
      activity = %{
        id: Ecto.UUID.generate(),
        inserted_at: ~N[2026-01-01 12:00:00],
        action: "goal_created",
        author: ctx.creator,
        comment_thread: nil,
        content: %{"goal" => ctx.goal},
        notifications: [],
        permissions: %Operately.Activities.Permissions{
          can_edit_comment_thread: false,
          can_comment_on_thread: false,
          can_view: true,
          can_acknowledge: false
        }
      }

      expected = %{
        __typename: "activity",
        id: Paths.activity_id(activity),
        inserted_at: "2026-01-01T12:00:00Z",
        action: "goal_created",
        author: Serializer.serialize(ctx.creator),
        comment_thread: nil,
        content: %{
          __typename: "activity_content_goal_created",
          goal: %{__typename: "goal", id: Paths.goal_id(ctx.goal), name: ctx.goal.name, my_role: ctx.goal.my_role}
        },
        notifications: [],
        permissions: Serializer.serialize(activity.permissions, level: :full)
      }

      assert ActivitySerializer.serialize(activity, comment_thread: :minimal) == expected

      hydrated = %{activity | content: %Operately.Activities.Content.GoalCreated{goal: ctx.goal}}
      assert ActivitySerializer.serialize(hydrated, comment_thread: :minimal) == expected
    end

    test "empty action payloads expose only their type name", ctx do
      actions = ~w(
        company_invitation_token_created company_member_removed discussion_editing goal_check_in_edit
        password_first_time_changed project_check_in_edit task_assignee_assignment task_closing
        task_name_editing task_priority_change task_reopening task_size_change task_status_change task_update
      )

      for action <- actions do
        module = Operately.Activities.content_module(action)
        stored_fields = module.__schema__(:fields)

        content =
          module
          |> struct()
          |> then(fn content ->
            Enum.reduce(
              [name: "Private name", email: "private@example.com", admin_name: "Private admin", admin_email: "admin@example.com", member_name: "Private member", member_email: "member@example.com"],
              content,
              fn {field, value}, content ->
                if field in stored_fields, do: Map.put(content, field, value), else: content
              end
            )
          end)

        activity = activity_fixture(ctx, action, content)
        assert ActivitySerializer.serialize(activity, comment_thread: :minimal).content == %{__typename: "activity_content_#{action}"}
      end
    end

    test "legacy goal edits keep target projections, order, and nil timeframes", ctx do
      alias Operately.Activities.Content.GoalEditing

      content = %GoalEditing{
        goal: ctx.goal,
        old_name: "Before",
        new_name: "After",
        old_champion_id: ctx.creator.id,
        new_champion_id: ctx.creator.id,
        old_reviewer_id: ctx.creator.id,
        new_reviewer_id: ctx.creator.id,
        old_champion: ctx.creator,
        new_champion: ctx.creator,
        old_reviewer: ctx.creator,
        new_reviewer: ctx.creator,
        added_targets: [
          %GoalEditing.AddedTarget{id: "first", name: "First"},
          %GoalEditing.AddedTarget{id: "second", name: "Second"}
        ],
        updated_targets: [
          %GoalEditing.UpdatedTarget{id: "third", old_name: "Old", new_name: "New"}
        ],
        deleted_targets: [
          %GoalEditing.DeletedTarget{id: "fourth", name: "Fourth"}
        ]
      }

      person = Serializer.serialize(ctx.creator, level: :essential)

      assert ActivitySerializer.serialize(activity_fixture(ctx, "goal_editing", content), comment_thread: :minimal).content == %{
               __typename: "activity_content_goal_editing",
               goal: %{__typename: "goal", id: Paths.goal_id(ctx.goal), name: ctx.goal.name, my_role: ctx.goal.my_role},
               old_name: "Before",
               new_name: "After",
               old_timeframe: nil,
               new_timeframe: nil,
               old_champion_id: ctx.creator.id,
               new_champion_id: ctx.creator.id,
               old_champion: person,
               new_champion: person,
               old_reviewer_id: ctx.creator.id,
               new_reviewer_id: ctx.creator.id,
               old_reviewer: person,
               new_reviewer: person,
               added_targets: [
                 %{__typename: "target", id: "first", name: "First"},
                 %{__typename: "target", id: "second", name: "Second"}
               ],
               updated_targets: [%{id: "third", old_name: "Old", new_name: "New"}],
               deleted_targets: [%{__typename: "target", id: "fourth", name: "Fourth"}]
             }
    end

    test "acknowledged check-ins retain loaded and stored identifiers", ctx do
      alias Operately.Activities.Content.ProjectCheckInAcknowledged
      check_in = %Operately.Projects.CheckIn{id: Ecto.UUID.generate(), inserted_at: ~N[2026-01-02 10:00:00], status: "on_track", description: %{type: "doc"}}
      project = Serializer.serialize(ctx.project, level: :essential)

      expected_check_in = %{
        __typename: "project_check_in",
        id: Paths.project_check_in_id(check_in),
        inserted_at: "2026-01-02T10:00:00Z",
        status: "on_track",
        description: %{type: "doc"}
      }

      cases = [
        {check_in, nil, Paths.project_check_in_id(check_in), expected_check_in},
        {nil, check_in.id, Operately.ShortUuid.encode!(check_in.id), nil},
        {%Ecto.Association.NotLoaded{}, check_in.id, Operately.ShortUuid.encode!(check_in.id), nil},
        {nil, nil, nil, nil}
      ]

      for {association, stored_id, expected_id, expected_association} <- cases do
        content = %ProjectCheckInAcknowledged{project: ctx.project, check_in: association, check_in_id: stored_id}

        assert ActivitySerializer.serialize(activity_fixture(ctx, "project_check_in_acknowledged", content), comment_thread: :minimal).content == %{
                 __typename: "activity_content_project_check_in_acknowledged",
                 project_id: Paths.project_id(ctx.project),
                 check_in_id: expected_id,
                 project: project,
                 check_in: expected_association
               }
      end
    end

    test "discussion postings retain the stored title when the discussion is missing or unloaded", ctx do
      alias Operately.Activities.Content.DiscussionPosting

      posting = %DiscussionPosting{space: ctx.space, title: "Published discussion"}

      expected = %{
        __typename: "activity_content_discussion_posting",
        space: %{__typename: "space", id: Paths.space_id(ctx.space), name: ctx.space.name},
        title: posting.title,
        discussion: nil
      }

      for content <- [posting, %{posting | discussion: nil}] do
        activity = activity_fixture(ctx, "discussion_posting", content)

        assert ActivitySerializer.serialize(activity, comment_thread: :minimal).content == expected
      end
    end

    test "other migrated content keeps its complete payload", ctx do
      discussion = %Operately.Messages.Message{id: Ecto.UUID.generate(), title: "Discussion", body: %{type: "doc"}}
      check_in = %Operately.Projects.CheckIn{id: Ecto.UUID.generate(), inserted_at: ~N[2026-01-02 10:00:00], status: "on_track", description: %{type: "doc"}}
      retrospective = %Operately.Projects.Retrospective{id: Ecto.UUID.generate(), inserted_at: ~N[2026-01-03 10:00:00], content: %{type: "doc"}}
      new_space = %Operately.Groups.Group{ctx.space | id: Ecto.UUID.generate(), name: "New space"}
      admin = %Operately.Activities.Content.CompanyAdminAdded.Person{id: ctx.creator.id, full_name: "Admin", email: "admin@example.com"}
      member = %Operately.Activities.Content.SpaceMembersAdded.Member{person_id: ctx.creator.id, person_name: "Member", access_level: 10}
      milestone = %Operately.Activities.Content.ProjectTimelineEdited.NewMilestones{milestone_id: Ecto.UUID.generate(), title: "New milestone", due_date: ~D[2026-02-01]}
      later_milestone = %Operately.Activities.Content.ProjectTimelineEdited.NewMilestones{milestone_id: Ecto.UUID.generate(), title: "Later milestone", due_date: ~D[2026-02-15]}
      update = %Operately.Activities.Content.ProjectTimelineEdited.MilestoneUpdate{milestone_id: Ecto.UUID.generate(), new_title: "Updated milestone", new_due_date: ~D[2026-03-01]}
      later_update = %Operately.Activities.Content.ProjectTimelineEdited.MilestoneUpdate{milestone_id: Ecto.UUID.generate(), new_title: "Later update", new_due_date: ~D[2026-03-15]}

      company = Serializer.serialize(ctx.company, level: :essential)
      person = Serializer.serialize(ctx.creator, level: :essential)
      project = Serializer.serialize(ctx.project, level: :essential)
      goal = %{__typename: "goal", id: Paths.goal_id(ctx.goal), name: ctx.goal.name, my_role: ctx.goal.my_role}
      space = %{__typename: "space", id: Paths.space_id(ctx.space), name: ctx.space.name}
      moved_space = %{__typename: "space", id: Paths.space_id(new_space), name: new_space.name}
      posted_discussion = %{__typename: "discussion", id: Paths.message_id(discussion), title: discussion.title, body: discussion.body}
      serialized_check_in = %{__typename: "project_check_in", id: Paths.project_check_in_id(check_in), inserted_at: "2026-01-02T10:00:00Z", status: "on_track", description: check_in.description}

      cases = [
        {"company_admin_added", %{company: ctx.company, people: [admin]}, %{company: company, people: [admin]}},
        {"company_admin_removed", %{company: ctx.company, person: ctx.creator}, %{company: company, person: person}},
        {"discussion_posting", %{space: ctx.space, title: "Original title", discussion: discussion}, %{space: space, title: "Original title", discussion: posted_discussion}},
        {"goal_archived", %{goal: ctx.goal}, %{goal: goal}},
        {"goal_discussion_creation", %{goal: ctx.goal, discussion: discussion}, %{goal: goal, discussion: Serializer.serialize(discussion)}},
        {"goal_reopening", %{goal: ctx.goal}, %{goal: goal}},
        {"goal_timeframe_editing", %{goal: ctx.goal}, %{goal: goal, old_timeframe: nil, new_timeframe: nil}},
        {"project_archived", %{project: ctx.project}, %{project: project}},
        {"project_retrospective_acknowledged", %{project: ctx.project, retrospective: retrospective},
         %{
           project_id: Paths.project_id(ctx.project),
           retrospective_id: Paths.project_retrospective_id(retrospective),
           project: project,
           retrospective: Serializer.serialize(retrospective, level: :essential)
         }},
        {"project_check_in_submitted", %{project: ctx.project, check_in: check_in}, %{project: project, check_in: serialized_check_in}},
        {"project_closed", %{project: ctx.project}, %{project: project}},
        {"project_contributor_removed", %{project: ctx.project, person: ctx.creator}, %{project: project, person: person}},
        {"project_created", %{project: ctx.project}, %{project: project}},
        {"project_goal_disconnection", %{project: ctx.project, goal: ctx.goal}, %{project: project, goal: goal}},
        {"project_moved", %{project: ctx.project, old_space: ctx.space, new_space: new_space}, %{project: project, old_space: space, new_space: moved_space}},
        {"project_pausing", %{project: ctx.project}, %{project: project}},
        {"project_renamed", %{project: ctx.project, old_name: "Before", new_name: "After"}, %{project: project, old_name: "Before", new_name: "After"}},
        {"project_resuming", %{project: ctx.project}, %{project: project}},
        {"project_timeline_edited",
         %{
           project: ctx.project,
           old_start_date: ~D[2026-01-01],
           new_start_date: ~D[2026-01-02],
           old_end_date: ~D[2026-04-01],
           new_end_date: ~D[2026-04-02],
           new_milestones: [milestone, later_milestone],
           milestone_updates: [update, later_update]
         },
         %{
           project: project,
           old_start_date: "2026-01-01",
           new_start_date: "2026-01-02",
           old_end_date: "2026-04-01",
           new_end_date: "2026-04-02",
           new_milestones: [Serializer.serialize(milestone), Serializer.serialize(later_milestone)],
           updated_milestones: [Serializer.serialize(update), Serializer.serialize(later_update)]
         }},
        {"space_member_removed", %{space: ctx.space, member: ctx.creator}, %{space: space, member: %{id: ctx.creator.id, full_name: ctx.creator.full_name}}},
        {"space_members_added", %{space: ctx.space, members: [member]}, %{space: space, members: [%{id: ctx.creator.id, full_name: "Member"}]}}
      ]

      for {action, attributes, expected} <- cases do
        module = Operately.Activities.content_module(action)
        content = struct(module, attributes)
        activity = activity_fixture(ctx, action, content)
        expected_content = Map.put(expected, :__typename, "activity_content_#{action}")

        assert ActivitySerializer.serialize(activity, comment_thread: :minimal) == expected_activity(activity, expected_content)
      end
    end

    test "comment replies keep minimal nested activities and distinct thread levels", ctx do
      thread = %Operately.Comments.CommentThread{id: Ecto.UUID.generate(), title: "Thread", message: %{type: "doc"}}
      comment = %Operately.Updates.Comment{id: Ecto.UUID.generate(), inserted_at: ~N[2026-01-02 10:00:00], content: %{type: "doc"}}
      referenced = %{activity_fixture(ctx, "goal_created", %Operately.Activities.Content.GoalCreated{goal: ctx.goal}) | comment_thread: thread}
      content = %Operately.Activities.Content.CommentAdded{comment: comment, activity: referenced}
      activity = %{activity_fixture(ctx, "comment_added", content) | comment_thread: thread}
      minimal_thread = %{__typename: "comment_thread", id: Operately.ShortUuid.encode!(thread.id), title: "Thread", message: Jason.encode!(thread.message)}
      nested_content = %{__typename: "activity_content_goal_created", goal: %{__typename: "goal", id: Paths.goal_id(ctx.goal), name: ctx.goal.name, my_role: ctx.goal.my_role}}
      nested_activity = expected_activity(referenced, nested_content) |> Map.put(:comment_thread, minimal_thread)

      expected_content = %{
        __typename: "activity_content_comment_added",
        comment: %{__typename: "comment", id: Paths.comment_id(comment), content: Jason.encode!(comment.content), inserted_at: "2026-01-02T10:00:00Z"},
        activity: nested_activity
      }

      assert ActivitySerializer.serialize(activity, comment_thread: :minimal) == expected_activity(activity, expected_content) |> Map.put(:comment_thread, minimal_thread)

      full_thread =
        Map.merge(minimal_thread, %{
          reactions: nil,
          comments: false,
          subscription_list: nil,
          potential_subscribers: nil,
          acknowledged_at: nil,
          acknowledged_by: nil
        })

      assert ActivitySerializer.serialize(activity, comment_thread: :full) == expected_activity(activity, expected_content) |> Map.put(:comment_thread, full_thread)

      loaded_thread = %{thread | comments: [comment], reactions: []}
      loaded_activity = %{activity | comment_thread: loaded_thread}

      loaded_comment = %{
        __typename: "comment",
        id: comment.id,
        content: Jason.encode!(comment.content),
        inserted_at: "2026-01-02T10:00:00Z",
        author: nil,
        reactions: nil
      }

      expected_loaded_thread = %{full_thread | comments: [loaded_comment], reactions: []}
      assert ActivitySerializer.serialize(loaded_activity, comment_thread: :full) == expected_activity(loaded_activity, expected_content) |> Map.put(:comment_thread, expected_loaded_thread)

      missing_content = %Operately.Activities.Content.CommentAdded{comment: %Ecto.Association.NotLoaded{}, activity: nil}
      missing_activity = activity_fixture(ctx, "comment_added", missing_content)
      assert ActivitySerializer.serialize(missing_activity, comment_thread: :minimal).content == %{__typename: "activity_content_comment_added", comment: nil, activity: nil}
    end

    test "full notifications embed migrated activity content", ctx do
      activity = activity_fixture(ctx, "goal_created", %Operately.Activities.Content.GoalCreated{goal: ctx.goal})
      notification = %Operately.Notifications.Notification{id: Ecto.UUID.generate(), inserted_at: ~N[2026-01-03 10:00:00], read: false, activity: activity}
      content = %{__typename: "activity_content_goal_created", goal: %{__typename: "goal", id: Paths.goal_id(ctx.goal), name: ctx.goal.name, my_role: ctx.goal.my_role}}

      assert Serializer.serialize(notification, level: :full) == %{
               __typename: "notification",
               id: notification.id,
               inserted_at: "2026-01-03T10:00:00Z",
               read: false,
               read_at: nil,
               activity: expected_activity(activity, content)
             }
    end

    test "tags catch-all content via Serializable registry" do
      content_struct = %Operately.Activities.Content.CompanyAdding{
        company_id: Ecto.UUID.generate(),
        company: nil
      }

      serialized = Serializer.serialize(content_struct, level: :essential)

      assert serialized.__typename == "activity_content_company_adding"
    end
  end

  defp activity_fixture(ctx, action, content) do
    %{
      id: Ecto.UUID.generate(),
      inserted_at: ~N[2026-01-01 12:00:00],
      action: action,
      author: ctx.creator,
      comment_thread: nil,
      content: content,
      notifications: [],
      permissions: %Operately.Activities.Permissions{}
    }
  end

  defp expected_activity(activity, content) do
    %{
      __typename: "activity",
      id: Paths.activity_id(activity),
      inserted_at: "2026-01-01T12:00:00Z",
      action: activity.action,
      author: Serializer.serialize(activity.author, level: :essential),
      comment_thread: nil,
      content: content,
      notifications: [],
      permissions: Serializer.serialize(activity.permissions, level: :full)
    }
  end
end
