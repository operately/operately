import Api from "@/api";
import { QueryClient, useMutation, useQueryClient } from "@tanstack/react-query";
import { invalidateWorkMapQueries } from "../workMap/workMapLifecycle";

export async function invalidateKpiQueries(queryClient: QueryClient): Promise<void> {
  await Promise.all([
    queryClient.invalidateQueries({ queryKey: Api.kpis.getKpiQueryKeyPrefix() }),
    queryClient.invalidateQueries({ queryKey: Api.kpis.listCompanyKpisQueryKeyPrefix() }),
    queryClient.invalidateQueries({ queryKey: Api.kpis.listKpisQueryKeyPrefix() }),
    queryClient.invalidateQueries({ queryKey: Api.work_maps.getKpiPinsQueryKeyPrefix() }),
    queryClient.invalidateQueries({ queryKey: Api.work_maps.searchKpisQueryKeyPrefix() }),
  ]);
}

export async function invalidateKpiReadingQueries(queryClient: QueryClient): Promise<void> {
  await Promise.all([
    invalidateKpiQueries(queryClient),
    invalidateWorkMapQueries(queryClient),
    queryClient.invalidateQueries({ queryKey: Api.goals.getQueryKeyPrefix() }),
    queryClient.invalidateQueries({ queryKey: Api.goals.listQueryKeyPrefix() }),
    queryClient.invalidateQueries({ queryKey: Api.goals.getCheckInQueryKeyPrefix() }),
    queryClient.invalidateQueries({ queryKey: Api.spaces.listToolsQueryKeyPrefix() }),
  ]);
}

export function useCreateKpi() {
  const queryClient = useQueryClient();

  return useMutation({
    ...Api.kpis.createKpiMutationOptions(),
    onSuccess: () => {
      void invalidateKpiQueries(queryClient);
    },
  });
}

export function useEditKpi() {
  const queryClient = useQueryClient();

  return useMutation({
    ...Api.kpis.editKpiMutationOptions(),
    onSuccess: () =>
      Promise.all([
        invalidateKpiQueries(queryClient),
        queryClient.invalidateQueries({ queryKey: Api.goals.getQueryKeyPrefix() }),
      ]),
  });
}

export function useDeleteKpi() {
  const queryClient = useQueryClient();

  return useMutation({
    ...Api.kpis.deleteKpiMutationOptions(),
    onSuccess: () => invalidateKpiReadingQueries(queryClient),
  });
}

export function useLogKpiEntry() {
  const queryClient = useQueryClient();

  return useMutation({
    ...Api.kpis.logKpiEntryMutationOptions(),
    onSuccess: () => invalidateKpiReadingQueries(queryClient),
  });
}

export function useEditKpiEntry() {
  const queryClient = useQueryClient();

  return useMutation({
    ...Api.kpis.editKpiEntryMutationOptions(),
    onSuccess: () => invalidateKpiReadingQueries(queryClient),
  });
}

export function useDeleteKpiEntry() {
  const queryClient = useQueryClient();

  return useMutation({
    ...Api.kpis.deleteKpiEntryMutationOptions(),
    onSuccess: () => invalidateKpiReadingQueries(queryClient),
  });
}

export function useAddKpiAnnotation() {
  const queryClient = useQueryClient();

  return useMutation({
    ...Api.kpis.addKpiAnnotationMutationOptions(),
    onSuccess: () => {
      void invalidateKpiQueries(queryClient);
    },
  });
}

export function useEditKpiAnnotation() {
  const queryClient = useQueryClient();

  return useMutation({
    ...Api.kpis.editKpiAnnotationMutationOptions(),
    onSuccess: () => {
      void invalidateKpiQueries(queryClient);
    },
  });
}

export function useDeleteKpiAnnotation() {
  const queryClient = useQueryClient();

  return useMutation({
    ...Api.kpis.deleteKpiAnnotationMutationOptions(),
    onSuccess: () => {
      void invalidateKpiQueries(queryClient);
    },
  });
}
