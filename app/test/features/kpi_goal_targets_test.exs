defmodule Operately.Features.KpiGoalTargetsTest do
  use Operately.FeatureCase
  alias Operately.Support.Features.KpiGoalTargetsSteps, as: Steps

  feature "create and edit a measured target from a KPI reading", ctx do
    ctx
    |> Steps.setup()
    |> Steps.record_reading()
    |> Steps.visit_goal()
    |> Steps.add_measured_target()
    |> Steps.edit_measured_target()
    |> Steps.verify_flag_off()
  end

  feature "follow the target source, correct its reading, and delete only the target", ctx do
    ctx
    |> Steps.setup()
    |> Steps.setup_measured_target()
    |> Steps.visit_goal()
    |> Steps.visit_target_source()
    |> Operately.Support.Features.KpiEntriesSteps.edit_latest_update(value: "128")
    |> Steps.visit_measured_goal()
    |> Steps.delete_measured_target()
  end

  feature "check-in authors can follow a measured reading to its source when enabled", ctx do
    ctx
    |> Steps.setup()
    |> Steps.setup_measured_target()
    |> Steps.verify_check_in_source()
  end
end
