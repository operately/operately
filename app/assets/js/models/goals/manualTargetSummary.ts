import type { GoalCheck, Target } from "@/api";
import { calculateTargetProgress } from "turboui";

/** Legacy goal summaries include manual targets and count the checklist as one progress component. */
export function manualTargetSummary(targets: Target[] = [], checklist: GoalCheck[] = []) {
  if (!targets.some((target) => target.baselinePeriod != null)) return null;

  const manual = targets.filter((target) => target.baselinePeriod == null);
  const percentages = manual.map((target) => calculateTargetProgress(target));
  if (checklist.length) {
    percentages.push((100 * checklist.filter((check) => check.completed).length) / checklist.length);
  }

  const pendingTarget = manual
    .filter((target) => target.from !== target.to && calculateTargetProgress(target) < 100)
    .sort((a, b) => (a.index ?? 0) - (b.index ?? 0))[0];
  const pendingCheck = checklist.filter((check) => !check.completed).sort((a, b) => a.index - b.index)[0];

  return {
    targets: manual,
    progress: percentages.length ? percentages.reduce((sum, value) => sum + value, 0) / percentages.length : 0,
    nextStep: pendingTarget?.name ?? pendingCheck?.name ?? "",
  };
}
