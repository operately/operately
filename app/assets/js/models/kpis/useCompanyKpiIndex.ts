import { useQuery } from "@tanstack/react-query";
import Api, { type KpisListCompanyKpisInput } from "@/api";
import { scopeCompanyQuery, type CompanyQueryContext } from "@/models/companies/companyQueryContext";
import { useCompanyKpiPinning } from "@/models/workMap/useCompanyKpiPinning";

export function useCompanyKpiIndex(
  context: CompanyQueryContext,
  input: KpisListCompanyKpisInput,
  { readOnly, goalFilterOpened }: { readOnly: boolean; goalFilterOpened: boolean },
) {
  const { pinning, retryPins } = useCompanyKpiPinning(context, readOnly);
  const results = useQuery(scopeCompanyQuery(Api.kpis.listCompanyKpisQueryOptions(input), context));
  const spaces = useQuery(scopeCompanyQuery(Api.spaces.listQueryOptions({ includePermissions: true }), context));
  const goalOptions = scopeCompanyQuery(Api.goals.listQueryOptions({}), context);
  const goals = useQuery({
    ...goalOptions,
    enabled: () => goalOptions.enabled() && (goalFilterOpened || Boolean(input.activeGoalId)),
  });
  const failedOptions = [spaces, goals].filter((options) => options.isError);

  const visibleSpaces = spaces.data?.spaces ?? [];
  const activeGoals = (goals.data?.goals ?? []).filter((g) => !g.isClosed && g.targets?.some((target) => target.kpiId));
  const writableSpaces = readOnly || !spaces.isSuccess ? [] : visibleSpaces.filter((s) => s.permissions?.canEdit);

  const pageResults = results.data;
  let pinnedCount = pageResults?.pinnedCount ?? 0;

  if (pinning && pageResults) {
    pinnedCount =
      input.query || input.spaceId || input.activeGoalId || input.hasActiveGoals !== undefined
        ? pageResults.kpis.reduce(
            (count, row) => count + Number(pinning.isPinned(row.kpi.id)) - Number(row.pinned),
            pinnedCount,
          )
        : pinning.count;
  }

  return {
    results,
    visibleSpaces,
    writableSpaces,
    activeGoals,
    pinning,
    retryPins,
    pinnedCount,
    retryOptions: failedOptions.length ? () => failedOptions.forEach((options) => void options.refetch()) : undefined,
  };
}
