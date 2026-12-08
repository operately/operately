import type { KpiPinChange, WorkMapV2PageProps } from "turboui";
import type { Company, Space } from "@/api";
import { useWorkMapKpiPins } from "@/models/workMap/useWorkMapKpiPins";
import { useEditableSpaces } from "@/models/spaces";
import { compareIds, usePaths } from "@/routes/paths";

export function useKpiStrip(
  company: Company,
  space: Space | undefined,
  canEdit: boolean,
  enabled: boolean,
): NonNullable<WorkMapV2PageProps["kpis"]> {
  const paths = usePaths();
  const scope = space ? { spaceId: space.id } : {};
  const { pins, setSearch, results, optimisticData, savePin } = useWorkMapKpiPins(scope, enabled);
  const destinations = useEditableSpaces({ enabled: enabled && !space && pins.data?.hasKpis === false });
  const createSpace = space
    ? space.permissions?.canEdit
      ? space
      : undefined
    : (destinations.data?.find((s) => compareIds(s.id, company.companySpaceId)) ?? destinations.data?.[0]);

  function save(change: KpiPinChange) {
    // The search endpoint returns one reading. Keep the chart already displayed in the strip.
    const suggestion = pins.data?.latestKpis.find((kpi) => compareIds(kpi.id, change.kpi.id));
    savePin(change.action === "pin" && suggestion ? { ...change, kpi: suggestion } : change);
  }

  return {
    pins: optimisticData?.kpis ?? [],
    latestKpis: optimisticData?.latestKpis ?? [],
    loading: pins.isPending,
    error: pins.isLoadingError,
    retry: () => void pins.refetch(),
    limit: pins.data?.pinLimit ?? 3,
    detailPath: (kpi) => paths.spaceKpiPath(kpi.spaceId, kpi.id),
    allPath: space ? paths.spaceKpisPath(space.id) : paths.companyKpisPath(),
    createPath: createSpace ? paths.spaceKpisPath(createSpace.id) + "?new=true" : undefined,
    search: setSearch,
    results: results.data?.kpis ?? [],
    searching: results.isPending,
    searchError: results.isError,
    retrySearch: () => void results.refetch(),
    hasMore: results.data?.hasMore ?? false,
    save: canEdit ? save : undefined,
  };
}
