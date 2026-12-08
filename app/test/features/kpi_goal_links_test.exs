defmodule Operately.Features.KpiGoalLinksTest do
  use Operately.FeatureCase
  alias Operately.Support.Features.KpiGoalLinksSteps, as: Steps

  feature "create and edit a measured target from a KPI already linked as a reference", ctx do
    ctx
    |> Steps.setup(:creator)
    |> Steps.record_reading()
    |> Steps.visit_goal()
    |> Steps.link_kpi()
    |> Steps.add_measured_target()
    |> Steps.edit_measured_target()
    |> Steps.open_measured_target_from_reference()
    |> Steps.verify_flag_off()
  end

  feature "follow the target source, correct its reading, and delete only the target", ctx do
    ctx
    |> Steps.setup(:creator)
    |> Steps.setup_measured_target()
    |> Steps.visit_goal()
    |> Steps.link_kpi()
    |> Steps.visit_target_source()
    |> Operately.Support.Features.KpiEntriesSteps.edit_latest_update(value: "128")
    |> Steps.visit_measured_goal()
    |> Steps.delete_measured_target()
  end

  feature "check-in authors can follow a measured reading to its source when enabled", ctx do
    ctx
    |> Steps.setup(:creator)
    |> Steps.setup_measured_target()
    |> Steps.verify_check_in_source()
  end

  feature "manage a cross-space link from either detail page", ctx do
    ctx
    |> Steps.setup()
    |> Steps.visit_goal()
    |> Steps.link_kpi()
    |> Steps.visit_linked_kpi()
    |> Steps.unlink_goal()
    |> Steps.link_goal()
    |> Steps.visit_linked_goal()
    |> Steps.unlink_kpi()
  end
end
