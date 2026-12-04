import { useTranslation } from "react-i18next";
import type { Goal } from "@/api";
import type { WorkMap } from "turboui";
import { usePaths } from "@/routes/paths";

export function useGoalDiscussionNavigation(goal: Goal, spaceWorkMapTab?: WorkMap.Filter) {
  const { t } = useTranslation();
  const paths = usePaths();
  const items: Array<{ to: string; label: string }> = [];

  if (goal.space) {
    items.push({ to: paths.spacePath(goal.space.id), label: goal.space.name });
    items.push({ to: paths.spaceWorkMapPath(goal.space.id, spaceWorkMapTab), label: t("Work Map") });
  } else {
    items.push({ to: paths.workMapPath("goals"), label: t("Work Map") });
  }
  items.push({ to: paths.goalPath(goal.id), label: goal.name });
  items.push({ to: paths.goalPath(goal.id, { tab: "discussions" }), label: t("Discussions") });

  return items;
}
