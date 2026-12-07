import { useState } from "react";
import type { GoalPage } from "turboui";
import { useCreateGoalTarget, useUpdateGoalTarget } from "@/models/goals/goalItemLifecycle";
import { useKpiDetail, useKpiSearch } from "@/models/kpis/kpiQueries";
import { compareIds } from "@/routes/paths";

type Editor = NonNullable<GoalPage.Props["kpiTargetEditor"]>;
type Selection = Pick<NonNullable<Editor["selection"]>, "source" | "target">;
type Search = NonNullable<Parameters<Editor["search"]>[0]>;

export function useKpiTargetEditor(goalId: string, enabled: boolean): Editor | undefined {
  const [session, setSession] = useState<{ goalId: string; draft: Selection | null; filter: Search | null } | null>(
    null,
  );
  const active = enabled && session?.goalId === goalId ? session : null;
  const selection = active?.draft;
  const filter = active?.filter;
  const results = useKpiSearch(filter);
  const detail = useKpiDetail(selection?.source.id);
  const create = useCreateGoalTarget();
  const update = useUpdateGoalTarget();

  if (!enabled) return undefined;

  return {
    picker: filter
      ? {
          ...filter,
          items: results.data?.kpis ?? [],
          hasMore: results.data?.hasMore ?? false,
          loading: results.isPending,
          error: results.isError,
          retry: () => void results.refetch(),
        }
      : null,
    search: (input) => setSession({ goalId, draft: selection ?? null, filter: input }),
    selection: selection
      ? {
          ...selection,
          kpi: detail.data?.kpi,
          keepBaseline: compareIds(selection.source.id, selection.target?.kpiId),
          error: detail.isError,
          retry: () => void detail.refetch(),
        }
      : null,
    open: (source, target) => setSession({ goalId, draft: { source, target }, filter: null }),
    close: () => setSession(null),
    save: async (input, createMore) => {
      if (!selection) throw new Error("A KPI must be selected to save a goal target");
      const attrs = { ...input, goalId, kpiId: selection.source.id };
      if (selection.target) await update.mutateAsync({ ...attrs, targetId: selection.target.id });
      else await create.mutateAsync(attrs);
      // A save can finish after the user opens another target.
      setSession((current) => {
        if (current?.draft !== selection) return current;
        return createMore ? { goalId, draft: null, filter: { query: "", offset: 0 } } : null;
      });
    },
  };
}
