defmodule Operately.Data.Change039AddSpaceToProjectTimelineEditedActivityTest do
  use Operately.DataCase

  alias Operately.Activities.Activity
  alias Operately.Data.Change039AddSpaceToProjectTimelineEditedActivity
  alias Operately.Repo

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_project(:project, :space)
    |> Factory.add_project_milestone(:milestone, :project, title: "New milestone")
  end

  test "backfills the space and preserves the existing activity content", ctx do
    content = %{
      "company_id" => ctx.company.id,
      "project_id" => ctx.project.id,
      "old_start_date" => "2024-10-01",
      "new_start_date" => "2024-10-14",
      "old_end_date" => nil,
      "new_end_date" => "2024-11-14",
      "milestone_updates" => [],
      "new_milestones" => [
        %{
          "milestone_id" => ctx.milestone.id,
          "title" => ctx.milestone.title,
          "due_date" => "2024-11-14"
        }
      ]
    }

    activity =
      Repo.insert!(%Activity{
        action: "project_timeline_edited",
        author_id: ctx.creator.id,
        content: content
      })

    assert {:ok, _} = Change039AddSpaceToProjectTimelineEditedActivity.run()

    updated_activity = Repo.get!(Activity, activity.id)
    assert updated_activity.content == Map.put(content, "space_id", ctx.space.id)
  end
end
