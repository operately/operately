import { useState } from "react";
import { hashKey, useMutation, useMutationState, useQuery, useQueryClient } from "@tanstack/react-query";
import { useTranslation } from "react-i18next";
import { applyKpiPinChange, showErrorToast, type KpiPinChange } from "turboui";
import Api, {
  ApiClient,
  type KpisListCompanyKpisResult,
  type WorkMapKpi,
  type WorkMapsGetKpiPinsInput,
  type WorkMapsGetKpiPinsResult,
} from "@/api";
import { assertPresent } from "@/utils/assertions";
import { compareIds } from "@/routes/paths";

export function useWorkMapKpiPins(scope: WorkMapsGetKpiPinsInput, enabled: boolean) {
  const pins = useQuery({ ...Api.work_maps.getKpiPinsQueryOptions(scope), enabled });
  const [search, setSearch] = useState<{ query: string; offset: number } | null>(null);
  const results = useQuery({
    ...Api.work_maps.searchKpisQueryOptions({ ...scope, ...search }),
    enabled: enabled && search !== null,
  });
  const { optimisticData, savePin } = useSaveWorkMapKpiPins(scope, pins.data);
  return { pins, optimisticData, setSearch, results, savePin };
}

export function useSaveWorkMapKpiPins(scope: WorkMapsGetKpiPinsInput, data: WorkMapsGetKpiPinsResult | undefined) {
  const { t } = useTranslation();
  const client = useQueryClient();
  const pinsKey = Api.work_maps.getKpiPinsQueryKey(scope);
  const indexKey = Api.kpis.listCompanyKpisQueryKeyPrefix();
  const scopeId = hashKey(pinsKey);
  const pending = useMutationState({
    filters: { mutationKey: pinsKey, exact: true, status: "pending" },
    select: (mutation) => mutation.state.variables as KpiPinChange,
  });
  const { mutationFn: persist } = Api.work_maps.saveLayoutAndHierarchyMutationOptions();

  assertPresent(persist, "Missing Work Map save mutation");

  const save = useMutation({
    mutationKey: pinsKey,
    // The API replaces the entire pin list. Each write must start from the last accepted list.
    scope: { id: scopeId },
    mutationFn: async (change: KpiPinChange, context) => {
      const confirmed = client.getQueryData<WorkMapsGetKpiPinsResult>(pinsKey);
      if (!confirmed) throw new Error("Pin list is unavailable");

      const kpis = applyKpiPinChange(confirmed.kpis, change);
      if (kpis.length > confirmed.pinLimit) throw new Error("Pin limit reached");
      if (kpis !== confirmed.kpis) {
        const input = { ...scope, pinnedKpiIds: kpis.map((kpi) => kpi.id) };
        // Preserve the original workspace headers if navigation happened while this save was queued.
        const switched = hashKey(Api.work_maps.getKpiPinsQueryKey(scope)) !== scopeId;
        const result = switched
          ? await scopedClient(pinsKey[1], pinsKey[2]).apiNamespaceWorkMaps.saveLayoutAndHierarchy(input)
          : await persist(input, context);
        if (!result.success) throw new Error("Could not save KPI pins");
      }
      return kpis;
    },
    onSuccess: async (kpis, change) => {
      await client.cancelQueries({ queryKey: pinsKey, exact: true });
      client.setQueryData<WorkMapsGetKpiPinsResult>(pinsKey, (current) => current && withPins(current, kpis));
      if (scope.spaceId || change.action === "move") return;

      const pinned = change.action === "pin";
      for (const [key, page] of client.getQueriesData<KpisListCompanyKpisResult>({ queryKey: indexKey })) {
        const row = page?.kpis.find((row) => compareIds(row.kpi.id, change.kpi.id));
        const filters = { queryKey: key, exact: true };
        const needsRefresh = client.getQueryState(key)?.isInvalidated || client.isFetching(filters);
        if (page && row && row.pinned !== pinned) {
          client.setQueryData<KpisListCompanyKpisResult>(key, {
            ...page,
            pinnedCount: page.pinnedCount + (pinned ? 1 : -1),
            kpis: page.kpis.map((item) => (item === row ? { ...item, pinned } : item)),
          });
        }
        // Other pages may share the count. An in-flight read may also predate this write.
        if (needsRefresh || (!row && (!page || page.totalCount > page.kpis.length))) {
          void client.invalidateQueries(filters);
        }
      }
    },
    onError: () => showErrorToast(t("Couldn’t save KPI pins"), t("Please try again.")),
    onSettled: () => {
      if (client.isMutating({ mutationKey: pinsKey, exact: true }) === 1) {
        // Refresh automatic strip suggestions after the last edit; the table already has its saved rows.
        void client.invalidateQueries({ queryKey: pinsKey, exact: true });
      }
    },
  });

  const optimisticPins = pending.reduce((pins, change) => {
    const next = applyKpiPinChange(pins, change);
    return data && next.length <= data.pinLimit ? next : pins;
  }, data?.kpis ?? []);
  return { optimisticData: data && withPins(data, optimisticPins), savePin: save.mutate };
}

// Keep available strip suggestions visible while the server fills any newly opened slot.
function withPins(data: WorkMapsGetKpiPinsResult, kpis: WorkMapKpi[]): WorkMapsGetKpiPinsResult {
  if (data.kpis === kpis) return data;
  const latestKpis = [...data.latestKpis, ...data.kpis]
    .filter((kpi) => !kpis.some((pin) => compareIds(pin.id, kpi.id)))
    .slice(0, 3 - kpis.length);
  return { ...data, kpis, latestKpis };
}

function scopedClient(basePath: string, headers: Record<string, string>) {
  const api = new ApiClient();
  api.setBasePath(basePath);
  api.setHeaders(headers);
  return api;
}
