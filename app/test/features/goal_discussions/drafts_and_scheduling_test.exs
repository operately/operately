defmodule Operately.Features.GoalDiscussions.DraftsAndSchedulingTest do
  use Operately.FeatureCase

  alias Operately.Support.Features.GoalDiscussionsSteps, as: Steps

  setup ctx, do: Steps.setup(ctx)

  @tag login_as: :champion
  feature "author saves, reopens, edits and discards a private draft", ctx do
    ctx
    |> Steps.save_private_draft()
    |> Steps.verify_private_as_reviewer()
    |> Steps.reopen_draft()
    |> Steps.discard_draft()
  end

  @tag login_as: :champion
  feature "author schedules, reschedules and returns to draft", ctx do
    ctx
    |> Steps.open_existing_draft()
    |> Steps.schedule_draft(7)
    |> Steps.reschedule_discussion(9)
    |> Steps.return_to_draft()
  end

  @tag login_as: :champion
  feature "a scheduled discussion becomes visible and notifies its recipients once on publication", ctx do
    ctx
    |> Steps.create_scheduled_discussion()
    |> Steps.verify_private_as_reviewer()
    |> Steps.publish_and_verify_delivery()
  end
end
