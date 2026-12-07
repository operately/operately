import { useQuery } from "@tanstack/react-query";
import Api, { type WorkMapsSearchKpisInput } from "@/api";

export function useKpiSearch(filter: WorkMapsSearchKpisInput | null | undefined) {
  return useQuery({
    ...Api.work_maps.searchKpisQueryOptions(filter ?? {}),
    enabled: filter != null,
  });
}

export function useKpiDetail(kpiId: string | undefined) {
  return useQuery({
    ...Api.kpis.getKpiQueryOptions({ kpiId: kpiId ?? "" }),
    enabled: kpiId !== undefined,
  });
}
