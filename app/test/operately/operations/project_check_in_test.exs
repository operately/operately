defmodule Operately.Operations.ProjectCheckInTest do
  use Operately.DataCase
  use Operately.Support.Notifications

  import Operately.CompaniesFixtures
  import Operately.NotificationsFixtures
  import Operately.PeopleFixtures
  import Operately.ProjectsFixtures

  alias Operately.Access
  alias Operately.Access.Binding
  alias Operately.Notifications.Subscription
  alias Operately.Support.RichText
  alias Operately.Operations.ProjectCheckIn

  setup do
    company = company_fixture()
    creator = person_fixture_with_account(%{company_id: company.id})
    champion = person_fixture_with_account(%{company_id: company.id})
    reviewer = person_fixture_with_account(%{company_id: company.id})

    project = project_fixture(%{
      company_id: company.id,
      creator_id: creator.id,
      champion_id: champion.id,
      reviewer_id: reviewer.id,
      group_id: company.company_space_id,
      company_access_level: Binding.no_access(),
      space_access_level: Binding.no_access(),
    })

    Enum.each(1..3, fn _ ->
      person = person_fixture_with_account(%{company_id: company.id})
      contributor_fixture(creator, %{
        project_id: project.id,
        person_id: person.id,
      })
    end)

    {:ok, %{company: company, creator: creator, champion: champion, reviewer: reviewer, project: project}}
  end

  test "Creating project check-in notifies only reviewer", ctx do
    {:ok, check_in} = Oban.Testing.with_testing_mode(:manual, fn ->
      ProjectCheckIn.run(ctx.champion, ctx.project, %{
        status: "on_track",
        content: RichText.rich_text("Some description"),
        send_to_everyone: false,
        subscriber_ids: [ctx.reviewer.id, ctx.champion.id],
        subscription_parent_type: :project_check_in
      })
    end)
    activity = get_activity(check_in)

    assert 0 == notifications_count(action: "project_check_in_submitted")

    dispatch_activity_notifications(activity.id)

    assert 1 == notifications_count(action: "project_check_in_submitted")

    notifications = fetch_notifications(activity.id, action: "project_check_in_submitted")

    assert Enum.find(notifications, &(&1.person_id == ctx.reviewer.id))
  end

  test "creates one subscription batch for the author, invitees, and mentions", ctx do
    content = RichText.rich_text(mentioned_people: [ctx.reviewer, ctx.creator]) |> Jason.decode!()
    caller = self()
    handler_id = {__MODULE__, make_ref()}

    :ok =
      :telemetry.attach(
        handler_id,
        [:operately, :repo, :query],
        fn _, _, metadata, _ ->
          if self() == caller and metadata.source == "subscriptions" do
            send(caller, {:subscription_query, handler_id, metadata.query})
          end
        end,
        nil
      )

    {:ok, check_in} =
      try do
        Oban.Testing.with_testing_mode(:manual, fn ->
          ProjectCheckIn.run(ctx.champion, ctx.project, %{
            status: "on_track",
            content: content,
            subscriber_ids: [ctx.reviewer.id, String.upcase(ctx.reviewer.id), ctx.reviewer.id],
            subscription_parent_type: :project_check_in
          })
        end)
      after
        :telemetry.detach(handler_id)
      end

    assert_received {:subscription_query, ^handler_id, query}
    assert String.starts_with?(query, ~s(INSERT INTO "subscriptions"))
    refute_received {:subscription_query, ^handler_id, _}

    subscriptions = Repo.all(from s in Subscription, where: s.subscription_list_id == ^check_in.subscription_list_id)

    assert Enum.sort(Enum.map(subscriptions, &{&1.person_id, &1.type, &1.canceled})) ==
             Enum.sort([
               {ctx.champion.id, :invited, false},
               {ctx.reviewer.id, :invited, false},
               {ctx.creator.id, :mentioned, false}
             ])
  end

  test "Creating project check-in notifies all contributors", ctx do
    contributors = Operately.Projects.list_project_contributors(ctx.project)

    {:ok, check_in} = Oban.Testing.with_testing_mode(:manual, fn ->
      ProjectCheckIn.run(ctx.champion, ctx.project, %{
        status: "on_track",
        content: RichText.rich_text("Some description"),
        send_to_everyone: false,
        subscriber_ids: Enum.map(contributors, &(&1.person_id)),
        subscription_parent_type: :project_check_in
      })
    end)
    activity = get_activity(check_in)

    assert 0 == notifications_count(action: "project_check_in_submitted")

    dispatch_activity_notifications(activity.id)

    assert 5 == notifications_count(action: "project_check_in_submitted")

    notifications = fetch_notifications(activity.id, action: "project_check_in_submitted")

    contributors
    |> Enum.filter(&(&1.person_id != ctx.champion.id))
    |> Enum.each(fn c ->
      assert Enum.find(notifications, &(&1.person_id == c.person_id))
    end)
  end

  test "Creating project check-in notifies all contributors if send_to_everyone is true", ctx do
    {:ok, check_in} = Oban.Testing.with_testing_mode(:manual, fn ->
      ProjectCheckIn.run(ctx.champion, ctx.project, %{
        status: "on_track",
        content: RichText.rich_text("Some description"),
        send_to_everyone: true,
        subscriber_ids: [],
        subscription_parent_type: :project_check_in
      })
    end)
    activity = get_activity(check_in)

    assert 0 == notifications_count(action: "project_check_in_submitted")

    dispatch_activity_notifications(activity.id)

    assert 5 == notifications_count(action: "project_check_in_submitted")

    notifications = fetch_notifications(activity.id, action: "project_check_in_submitted")

    Operately.Projects.list_project_contributors(ctx.project)
    |> Enum.filter(&(&1.person_id != ctx.champion.id))
    |> Enum.each(fn c ->
      assert Enum.find(notifications, &(&1.person_id == c.person_id))
    end)
  end

  test "Creating project check-in does not notify creator", ctx do
    {:ok, check_in} = Oban.Testing.with_testing_mode(:manual, fn ->
      ProjectCheckIn.run(ctx.champion, ctx.project, %{
        status: "on_track",
        content: RichText.rich_text("Some description"),
        send_to_everyone: false,
        subscriber_ids: [ctx.champion.id],
        subscription_parent_type: :project_check_in
      })
    end)

    activity = get_activity(check_in)
    dispatch_activity_notifications(activity.id)

    assert 0 == notifications_count(action: "project_check_in_submitted")
  end

  test "broadcast excludes contributors without project access or active membership", ctx do
    no_access = person_fixture_with_account(%{company_id: ctx.company.id})
    inactive = person_fixture_with_account(%{company_id: ctx.company.id})

    for person <- [no_access, inactive] do
      contributor_fixture(ctx.creator, %{project_id: ctx.project.id, person_id: person.id})
    end

    context = Access.get_context!(project_id: ctx.project.id)
    Access.unbind_person(context, no_access.id)
    {:ok, _} = Operately.People.update_person(inactive, %{suspended: true, suspended_at: DateTime.utc_now()})

    check_in = create_broadcast_check_in(ctx)
    activity = get_activity(check_in)
    dispatch_activity_notifications(activity.id)

    recipient_ids = fetch_notifications(activity.id, action: "project_check_in_submitted") |> Enum.map(& &1.person_id)
    assert ctx.reviewer.id in recipient_ids
    refute no_access.id in recipient_ids
    refute inactive.id in recipient_ids
  end

  test "broadcast includes a contributor with inherited project access", ctx do
    person = person_fixture_with_account(%{company_id: ctx.company.id})
    contributor_fixture(ctx.creator, %{project_id: ctx.project.id, person_id: person.id})

    context = Access.get_context!(project_id: ctx.project.id)
    Access.unbind_person(context, person.id)
    company_group = Access.get_group!(company_id: ctx.company.id, tag: :standard)
    binding = Access.get_binding!(context_id: context.id, group_id: company_group.id)
    {:ok, _} = Access.update_binding(binding, %{access_level: Binding.view_access()})

    check_in = create_broadcast_check_in(ctx)
    activity = get_activity(check_in)
    dispatch_activity_notifications(activity.id)

    assert Enum.any?(fetch_notifications(activity.id, action: "project_check_in_submitted"), &(&1.person_id == person.id))
  end

  test "broadcast respects a canceled check-in subscription", ctx do
    check_in = create_broadcast_check_in(ctx)

    subscription_fixture(
      subscription_list_id: check_in.subscription_list_id,
      person_id: ctx.reviewer.id,
      canceled: true
    )

    activity = get_activity(check_in)
    dispatch_activity_notifications(activity.id)

    notifications = fetch_notifications(activity.id, action: "project_check_in_submitted")
    assert length(notifications) == 4
    refute Enum.any?(notifications, &(&1.person_id == ctx.reviewer.id))
  end

  test "Creating project check-in notifies mentioned person", ctx do
    person = person_fixture_with_account(%{company_id: ctx.company.id})
    content = RichText.rich_text(mentioned_people: [person]) |> Jason.decode!()
    action = "project_check_in_submitted"

    # Without permissions
    {:ok, check_in} = ProjectCheckIn.run(ctx.champion, ctx.project, %{
      status: "on_track",
      content: content,
      send_to_everyone: false,
      subscriber_ids: [],
      subscription_parent_type: :project_check_in
    })
    activity = get_activity(check_in)

    assert notifications_count(action: action) == 0
    assert fetch_notifications(activity.id, action: action) == []

    # With permissions
    contributor_fixture(ctx.creator, %{project_id: ctx.project.id, person_id: person.id})

    {:ok, check_in} = ProjectCheckIn.run(ctx.champion, ctx.project, %{
      status: "on_track",
      content: content,
      send_to_everyone: false,
      subscriber_ids: [],
      subscription_parent_type: :project_check_in
    })
    activity = get_activity(check_in)
    notifications = fetch_notifications(activity.id, action: action)

    assert notifications_count(action: action) == 1
    assert hd(notifications).person_id == person.id
  end

  #
  # Helpers
  #

  defp create_broadcast_check_in(ctx) do
    {:ok, check_in} =
      Oban.Testing.with_testing_mode(:manual, fn ->
        ProjectCheckIn.run(ctx.champion, ctx.project, %{
          status: "on_track",
          content: RichText.rich_text("Some description"),
          send_to_everyone: true,
          subscriber_ids: [],
          subscription_parent_type: :project_check_in
        })
      end)

    check_in
  end

  defp get_activity(check_in) do
    from(a in Operately.Activities.Activity,
      where: a.action == "project_check_in_submitted" and a.content["check_in_id"] == ^check_in.id
    )
    |> Repo.one()
  end
end
