defmodule Operately.DemoTest do
  use Operately.DataCase
  use Oban.Testing, repo: Operately.Repo

  import Operately.PeopleFixtures

  alias Operately.Activities.{Activity, NotificationDispatcher}
  alias Operately.ContextualDates.ContextualDate
  alias Operately.Kpis
  alias Operately.Messages.Message
  alias Operately.ResourceHubs.DocumentVersion
  alias Operately.Repo

  test "it creates a demo company without failures" do
    account = account_fixture(%{full_name: "Peter Parker", email: "peter.parker@localhost"})

    assert {:ok, company} = Operately.Demo.run(account, "Acme Inc.", "CEO")
    assert %Operately.Companies.Company{} = company
    assert company.name == "Acme Inc."
    assert length(Operately.People.list_people(company.id)) == 17
  end

  test "seeds KPI history only in Marketing, Finance, and Product" do
    %{account: account} = Operately.Support.Factory.add_account(%{}, :account)
    today = Date.utc_today()

    assert {:ok, company} = Operately.Demo.run(account, "Acme Inc.", "CEO")

    kpis_by_space =
      company.id
      |> Operately.Groups.list_groups_for_company()
      |> Enum.map(fn space -> {space.name, Kpis.list_kpis_with_recent_entries(space.id)} end)
      |> Enum.reject(fn {_space, kpis} -> kpis == [] end)
      |> Map.new()

    assert Enum.sort(Map.keys(kpis_by_space)) == ["Finance", "Marketing", "Product"]

    week_start = Date.beginning_of_week(today)
    month_start = Date.beginning_of_month(today)

    expected_periods = %{
      weekly: Enum.map(-6..-1, &Date.add(week_start, &1 * 7)),
      monthly: Enum.map(-6..-1, &Date.shift(month_start, month: &1))
    }

    for {_space, kpis} <- kpis_by_space do
      assert length(kpis) in 3..4

      for kpi <- kpis do
        assert Enum.map(kpi.entries, & &1.period) == Map.fetch!(expected_periods, kpi.cadence)
        assert length(Enum.uniq_by(kpi.entries, & &1.value)) > 1
        assert kpi.champion
      end
    end
  end

  test "creates 1 to 2 project templates for each space" do
    account = account_fixture(%{full_name: "Peter Parker", email: "peter.parker@localhost"})

    assert {:ok, company} = Operately.Demo.run(account, "Acme Inc.", "CEO")

    spaces = Operately.Groups.list_groups_for_company(company.id)
    assert length(spaces) > 0

    templates = company_project_templates(company.id)
    templates_by_space = Enum.group_by(templates, & &1.space_id)

    Enum.each(spaces, fn space ->
      count = length(Map.get(templates_by_space, space.id, []))
      assert count in 1..2, "#{space.name} has #{count} project templates, expected 1 or 2"
    end)

    assert Enum.all?(templates, fn template ->
             length(template.milestones) > 0 and length(template.tasks) > 0
           end)
  end

  test "it does not enqueue activity notification jobs while building the demo" do
    account = account_fixture(%{full_name: "Peter Parker", email: "peter.parker@localhost"})

    Oban.Testing.with_testing_mode(:manual, fn ->
      assert {:ok, company} = Operately.Demo.run(account, "Acme Inc.", "CEO")
      assert %Operately.Companies.Company{} = company
      assert all_enqueued(worker: NotificationDispatcher) == []
    end)
  end

  test "most demo people have descriptions" do
    account = account_fixture(%{full_name: "Peter Parker", email: "peter.parker@localhost"})

    assert {:ok, company} = Operately.Demo.run(account, "Acme Inc.", "CEO")

    people = Operately.People.list_people(company.id)
    described_count = Enum.count(people, fn person -> person.description end)

    assert described_count > div(length(people), 2)
  end

  test "all demo goals have descriptions and one or two discussions" do
    account = account_fixture(%{full_name: "Peter Parker", email: "peter.parker@localhost"})

    assert {:ok, company} = Operately.Demo.run(account, "Acme Inc.", "CEO")

    goals = Operately.Goals.list_goals(%{company_id: company.id, space_id: nil})

    assert length(goals) > 0

    for goal <- goals do
      assert String.trim(Operately.MD.RichText.render(goal.description)) != ""

      count = Repo.aggregate(Message.for_goal(goal.id), :count)
      assert count in 1..2, "#{goal.name} has #{count} discussions"
    end
  end

  test "project template creation" do
    account = account_fixture(%{full_name: "Peter Parker", email: "peter.parker@localhost"})

    data = %{
      people: [],
      spaces: [],
      goals: [],
      projects: [],
      project_templates: [
        %{
          key: :launch_template,
          name: "Feature Launch",
          space: :company_space,
          champion: :owner,
          duration_days: 21,
          description: "A reusable launch plan.",
          contributors: [],
          milestones: [
            %{
              title: "Scope locked",
              due_offset_days: 7,
              tasks: [
                %{
                  name: "Write the problem statement",
                  description: "Describe the customer problem and success criteria.",
                  assignee: :owner,
                  due_offset_days: 3,
                  priority: "high",
                  size: "small"
                }
              ]
            }
          ]
        }
      ]
    }

    assert {:ok, company} = Operately.Demo.run(account, "Acme Inc.", "CEO", data)

    [template] = company_project_templates(company.id)

    assert template.name == "Feature Launch"
    assert template.duration_days == 21
    assert length(template.milestones) == 1
    assert length(template.tasks) == 1
    assert hd(template.milestones).title == "Scope locked"
    assert hd(template.tasks).name == "Write the problem statement"
  end

  test "milestone creation" do
    account = account_fixture(%{full_name: "Peter Parker", email: "peter.parker@localhost"})
    today = Date.utc_today()

    data = %{
      people: [%{key: :champion, name: "Avery Jones", title: "Project Lead", avatar: nil}],
      spaces: [],
      goals: [],
      projects: [
        %{
          key: :alpha,
          name: "Alpha",
          space: :company_space,
          champion: :champion,
          contributors: [],
          check_in: nil,
          start_offset_days: -6,
          due_in_days: 14,
          milestones: [
            %{title: "M1", status: :done},
            %{title: "M2", status: :pending, tasks: [%{name: "Prepare release notes"}]}
          ]
        }
      ]
    }

    assert {:ok, company} = Operately.Demo.run(account, "Acme Inc.", "CEO", data)
    assert {:ok, project} = Operately.Projects.Project.get(:system, company_id: company.id, name: "Alpha", opts: [preload: :champion])
    assert {:ok, m1} = Operately.Projects.Milestone.get(:system, project_id: project.id, title: "M1", opts: [preload: :subscription_list])
    assert {:ok, m2} = Operately.Projects.Milestone.get(:system, project_id: project.id, title: "M2", opts: [preload: :subscription_list])

    assert project.timeframe.contextual_start_date == ContextualDate.create_day_date(Date.add(today, -6))
    assert project.timeframe.contextual_end_date == ContextualDate.create_day_date(Date.add(today, 14))

    for {milestone, due_in_days} <- [{m1, 4}, {m2, 14}] do
      assert milestone.timeframe.contextual_start_date == ContextualDate.create_day_date(today)
      assert milestone.timeframe.contextual_end_date == ContextualDate.create_day_date(Date.add(today, due_in_days))
      assert milestone.creator_id == project.champion.id
      assert milestone.description == Operately.Demo.RichText.from_string("")
      assert milestone.subscription_list_id == milestone.subscription_list.id
      assert milestone.subscription_list.parent_id == milestone.id
      assert milestone.subscription_list.parent_type == :project_milestone
    end

    assert m1.status == :done
    assert NaiveDateTime.to_date(m1.completed_at) == today
    assert m2.status == :pending
    assert is_nil(m2.completed_at)

    task = Repo.get_by!(Operately.Tasks.Task, project_id: project.id, name: "Prepare release notes")
    assert task.milestone_id == m2.id

    refute Repo.exists?(from a in Activity, where: a.action == "project_timeline_edited" and a.content["project_id"] == ^project.id)
  end

  test "project check-in history" do
    account = account_fixture(%{full_name: "Peter Parker", email: "peter.parker@localhost"})

    data = %{
      people: [],
      spaces: [],
      goals: [],
      projects: [
        %{
          key: :alpha,
          name: "Alpha",
          space: :company_space,
          champion: :owner,
          contributors: [],
          check_ins: [
            %{status: :caution, content: "First check-in", days_ago: 14},
            %{status: :on_track, content: "Second check-in", days_ago: 7}
          ],
          milestones: []
        }
      ]
    }

    assert {:ok, company} = Operately.Demo.run(account, "Acme Inc.", "CEO", data)
    assert {:ok, project} = Operately.Projects.Project.get(:system, company_id: company.id, name: "Alpha", opts: [preload: :check_ins])

    assert length(project.check_ins) == 2
    assert Enum.any?(project.check_ins, &(&1.status == :caution))
    assert Enum.any?(project.check_ins, &(&1.status == :on_track))
    assert Enum.any?(project.check_ins, &(Date.diff(Date.utc_today(), NaiveDateTime.to_date(&1.inserted_at)) == 14))
  end

  test "goal creation" do
    account = account_fixture(%{full_name: "Peter Parker", email: "peter.parker@localhost"})

    data = %{
      people: [],
      spaces: [],
      goals: [
        %{
          key: :yearly_goal,
          name: "Yearly Goal",
          space: :company_space,
          champion: :owner,
          reviewer: :owner,
          timeframe: :current_year,
          targets: [
            %{name: "A", from: 0, to: 5, unit: "units"},
            %{name: "B", from: 0, to: 5, unit: "units"}
          ],
          update: nil
        },
        %{
          key: :quarterly_goal,
          name: "Quarterly Goal",
          space: :company_space,
          champion: :owner,
          reviewer: :owner,
          targets: [
            %{name: "A", from: 0, to: 5, unit: "units"},
            %{name: "B", from: 0, to: 5, unit: "units"}
          ],
          update: nil
        }
      ],
      projects: []
    }

    assert {:ok, company} = Operately.Demo.run(account, "Acme Inc.", "CEO", data)
    assert {:ok, goal1} = Operately.Goals.Goal.get(:system, company_id: company.id, name: "Yearly Goal")
    assert {:ok, goal2} = Operately.Goals.Goal.get(:system, company_id: company.id, name: "Quarterly Goal")

    assert goal1.timeframe.contextual_start_date.date_type == :year
    assert goal1.timeframe.contextual_end_date.date_type == :year

    assert goal2.timeframe.contextual_start_date.date_type == :quarter
    assert goal2.timeframe.contextual_end_date.date_type == :quarter

    assert Operately.MD.RichText.render(goal1.description) =~ "yearly goal"
    assert Operately.MD.RichText.render(goal2.description) =~ "quarterly goal"
  end

  test "goal update status" do
    account = account_fixture(%{full_name: "Peter Parker", email: "peter.parker@localhost"})

    data = %{
      people: [],
      spaces: [],
      goals: [
        %{
          key: :quarterly_goal,
          name: "Quarterly Goal",
          space: :company_space,
          champion: :owner,
          reviewer: :owner,
          targets: [
            %{name: "A", from: 0, to: 5, unit: "units"},
            %{name: "B", from: 0, to: 5, unit: "units"}
          ],
          update: %{
            status: :caution,
            content: "Progress needs attention.",
            target_values: [1, 2]
          }
        }
      ],
      projects: []
    }

    assert {:ok, company} = Operately.Demo.run(account, "Acme Inc.", "CEO", data)
    assert {:ok, goal} = Operately.Goals.Goal.get(:system, company_id: company.id, name: "Quarterly Goal")

    assert goal.last_update_status == :caution
  end

  test "creates documents and links in project and goal resource hubs" do
    account = account_fixture(%{full_name: "Peter Parker", email: "peter.parker@localhost"})

    assert {:ok, company} = Operately.Demo.run(account, "Acme Inc.", "CEO")

    assert {:ok, project} =
             Operately.Projects.Project.get(:system, company_id: company.id, name: "Ship collaborative docs beta")

    assert {:ok, goal} =
             Operately.Goals.Goal.get(:system, company_id: company.id, name: "Grow self-serve revenue")

    project_hub = Operately.ResourceHubs.list_resource_hubs(project) |> List.first()
    goal_hub = Operately.ResourceHubs.list_resource_hubs(goal) |> List.first()

    project_documents = Operately.ResourceHubs.list_documents(project_hub)
    project_links = Operately.ResourceHubs.list_links(project_hub)
    goal_documents = Operately.ResourceHubs.list_documents(goal_hub)
    goal_links = Operately.ResourceHubs.list_links(goal_hub)

    assert Enum.any?(project_documents, &(&1.name == "Collaborative Docs Beta Release Plan"))
    assert Enum.any?(project_links, &(&1.type == :figma))
    assert Enum.any?(goal_documents, &(&1.name == "Self-Serve Growth Experiments Log"))
    assert Enum.any?(goal_links, &(&1.type == :google_sheet))
  end

  test "demo documents capture version history" do
    account = account_fixture(%{full_name: "Peter Parker", email: "peter.parker@localhost"})

    assert {:ok, company} = Operately.Demo.run(account, "Acme Inc.", "CEO")

    documents = company_documents(company.id)
    assert length(documents) > 0

    Enum.each(documents, fn document ->
      versions = DocumentVersion.list_for_document(document.id)
      version_numbers = Enum.map(versions, & &1.version_number) |> Enum.sort()

      assert document.current_version == length(versions)
      assert version_numbers == Enum.to_list(1..document.current_version)
      assert Enum.find(versions, &(&1.version_number == 1)).origin == :created
      assert Enum.find(versions, &(&1.version_number == document.current_version)).title == document.name
    end)

    multi_version_count = Enum.count(documents, &(&1.current_version >= 2))
    assert multi_version_count == length(documents)

    playbook = Enum.find(documents, &(&1.name == "Product Development Playbook"))
    beta_plan = Enum.find(documents, &(&1.name == "Collaborative Docs Beta Release Plan"))
    architecture = Enum.find(documents, &(&1.name == "Technical Architecture Overview"))
    handbook = Enum.find(documents, &(&1.name == "Employee Handbook"))

    assert playbook.current_version == 3
    assert beta_plan.current_version == 3
    assert architecture.current_version == 3
    assert handbook.current_version == 3

    assert Enum.find(DocumentVersion.list_for_document(playbook.id), &(&1.version_number == 2)).origin == :edited
    assert Enum.find(DocumentVersion.list_for_document(playbook.id), &(&1.version_number == 3)).origin == :edited
  end

  test "document edits create sequential versions" do
    account = account_fixture(%{full_name: "Peter Parker", email: "peter.parker@localhost"})

    data = %{
      people: [],
      spaces: [],
      goals: [],
      projects: [],
      documents: [
        %{
          key: :handbook,
          space: :company_space,
          name: "Handbook",
          days_ago: 5,
          content: "First draft",
          edits: [
            %{
              author: :owner,
              days_ago: 2,
              name: "Company Handbook",
              content: "Second draft with title change"
            }
          ]
        }
      ]
    }

    assert {:ok, company} = Operately.Demo.run(account, "Acme Inc.", "CEO", data)

    document =
      company_documents(company.id)
      |> Enum.find(&(&1.name == "Company Handbook"))

    versions = DocumentVersion.list_for_document(document.id) |> Enum.sort_by(& &1.version_number)

    assert document.current_version == 2

    assert Enum.map(versions, &{&1.version_number, &1.origin, &1.title}) == [
             {1, :created, "Handbook"},
             {2, :edited, "Company Handbook"}
           ]

    assert Date.diff(Date.utc_today(), NaiveDateTime.to_date(Enum.at(versions, 0).inserted_at)) == 5
    assert Date.diff(Date.utc_today(), NaiveDateTime.to_date(Enum.at(versions, 1).inserted_at)) == 2
  end

  defp company_project_templates(company_id) do
    import Ecto.Query

    from(t in Operately.ProjectTemplates.ProjectTemplate,
      where: t.company_id == ^company_id,
      preload: [:milestones, :tasks, :space]
    )
    |> Repo.all()
  end

  defp company_documents(company_id) do
    import Ecto.Query

    from(d in Operately.ResourceHubs.Document,
      join: n in assoc(d, :node),
      join: h in assoc(n, :resource_hub),
      left_join: s in assoc(h, :space),
      left_join: p in assoc(h, :project),
      left_join: g in assoc(h, :goal),
      where: s.company_id == ^company_id or p.company_id == ^company_id or g.company_id == ^company_id
    )
    |> Repo.all()
  end
end
