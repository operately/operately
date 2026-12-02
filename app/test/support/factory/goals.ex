defmodule Operately.Support.Factory.Goals do
  alias Operately.Access.Binding
  alias Operately.ContextualDates.Timeframe
  alias Operately.Support.RichText

  def add_goal(ctx, testid, space_name, opts \\ []) do
    name = Keyword.get(opts, :name, "some name")
    company_access = Keyword.get(opts, :company_access, Binding.view_access())
    space_access = Keyword.get(opts, :space_access, Binding.comment_access())
    champion = Keyword.get(opts, :champion, :creator)
    reviewer = Keyword.get(opts, :reviewer, :creator)
    parent_goal = Keyword.get(opts, :parent_goal)

    goal =
      Operately.GoalsFixtures.goal_fixture(ctx.creator, %{
        name: name,
        targets: opts[:targets],
        parent_goal_id: parent_goal && ctx[parent_goal].id,
        space_id: ctx[space_name].id,
        champion_id: ctx[champion].id,
        reviewer_id: ctx[reviewer].id,
        company_access_level: company_access,
        space_access_level: space_access,
        timeframe: opts[:timeframe] || Timeframe.current_year()
      })

    Map.put(ctx, testid, goal)
  end

  def add_goal_update(ctx, testid, goal_name, person_name, opts \\ []) do
    goal = Map.fetch!(ctx, goal_name)
    person = Map.fetch!(ctx, person_name)
    status = Keyword.get(opts, :status, "on_track")

    update = Operately.GoalsFixtures.goal_update_fixture(person, goal, status: status)
    {:ok, goal} = Operately.Goals.update_goal(goal, %{last_check_in_id: update.id})

    ctx
    |> Map.put(testid, update)
    |> Map.put(goal_name, goal)
  end

  def set_goal_next_update_date(ctx, goal_name, date) do
    goal = Map.fetch!(ctx, goal_name)

    goal
    |> Operately.Goals.Goal.changeset(%{next_update_scheduled_at: date})
    |> Operately.Repo.update()

    Map.put(ctx, goal_name, goal)
  end

  def add_goal_target(ctx, testid, goal_name, attrs \\ []) do
    goal = Map.fetch!(ctx, goal_name)
    target = Operately.GoalsFixtures.goal_target_fixture(goal, attrs)

    Map.put(ctx, testid, target)
  end

  def add_goal_discussion(ctx, testid, goal_name, opts \\ []) do
    goal = Map.fetch!(ctx, goal_name)
    title = Keyword.get(opts, :title, "some title")
    message = Keyword.get(opts, :message, RichText.rich_text("content"))

    {:ok, discussion} =
      Operately.Operations.DiscussionPosting.run(ctx.creator, goal, %{
        post_as_draft: opts[:post_as_draft],
        scheduled_at: opts[:scheduled_at],
        title: title,
        content: message,
        send_notifications_to_everyone: false,
        subscriber_ids: []
      })

    Map.put(ctx, testid, %{discussion | goal: goal})
  end

  def add_legacy_goal_discussion(ctx, testid, goal_name) do
    goal = Map.fetch!(ctx, goal_name)
    activity = Operately.Repo.insert!(%Operately.Activities.Activity{
      action: "goal_discussion_creation",
      author_id: ctx.creator.id,
      content: %{"goal_id" => goal.id}
    })
    thread = Operately.Repo.insert!(%Operately.Comments.CommentThread{
      parent_type: :activity,
      parent_id: activity.id,
      title: "Discussion",
      message: RichText.rich_text("Content")
    })
    activity |> Ecto.Changeset.change(comment_thread_id: thread.id) |> Operately.Repo.update!()
    Map.put(ctx, testid, thread)
  end

  def close_goal(ctx, testid, opts \\ []) do
    goal = Map.fetch!(ctx, testid)
    author = Map.fetch!(ctx, Keyword.get(opts, :author, :creator))
    success = Keyword.get(opts, :success, "success")
    success_status = Keyword.get(opts, :success_status, "achieved")
    retrospective = Keyword.get(opts, :retrospective, RichText.rich_text("content"))

    {:ok, goal} =
      Operately.Operations.GoalClosing.run(author, goal, %{
        success: success,
        success_status: success_status,
        content: retrospective,
        send_notifications_to_everyone: true,
        subscriber_ids: [],
        subscription_parent_type: :comment_thread
      })

    Map.put(ctx, testid, goal)
  end

  def reopen_goal(ctx, testid, opts \\ []) do
    goal = Map.fetch!(ctx, testid)
    message = Keyword.get(opts, :message, RichText.rich_text("content"))

    {:ok, goal} =
      Operately.Operations.GoalReopening.run(ctx.creator, goal, %{
        content: message,
        send_notifications_to_everyone: true,
        subscriber_ids: [],
        subscription_parent_type: :comment_thread
      })

    Map.put(ctx, testid, goal)
  end

  def add_goal_check(ctx, testid, goal_name, opts \\ []) do
    goal = Map.fetch!(ctx, goal_name)
    name = Keyword.get(opts, :name, "Some check")
    completed = Keyword.get(opts, :completed, false)
    completed_at = if completed, do: Keyword.get(opts, :completed_at, DateTime.utc_now()), else: nil
    creator = Keyword.get(opts, :creator, :creator)

    check_count =
      goal
      |> Operately.Repo.preload(:checks)
      |> Map.get(:checks, [])
      |> Enum.count()

    {:ok, check} =
      Operately.Repo.insert(
        Operately.Goals.Check.changeset(%{
          goal_id: goal.id,
          creator_id: ctx[creator].id,
          name: name,
          completed: completed,
          completed_at: completed_at,
          index: check_count + 1
        })
      )

    Map.put(ctx, testid, check)
  end

  def acknowledge_goal_update(ctx, update_name, person_name) do
    update =
      ctx
      |> Map.fetch!(update_name)
      |> Operately.Repo.preload(:goal)

    person = Map.fetch!(ctx, person_name)

    {:ok, update} = Operately.Operations.GoalUpdateAcknowledging.run(person, update)

    Map.put(ctx, update_name, update)
  end

  def set_goal_reviewer(ctx, goal_name, reviewer_name) do
    goal = Map.fetch!(ctx, goal_name)
    reviewer = Map.fetch!(ctx, reviewer_name)

    {:ok, goal} = Operately.Goals.update_goal(goal, %{reviewer_id: reviewer.id})

    Map.put(ctx, goal_name, goal)
  end
end
