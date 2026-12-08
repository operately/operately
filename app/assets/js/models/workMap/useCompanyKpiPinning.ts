import { useQuery } from "@tanstack/react-query";
import Api, { type WorkMapKpi } from "@/api";
import { scopeCompanyQuery, type CompanyQueryContext } from "@/models/companies/companyQueryContext";
import { useSaveWorkMapKpiPins } from "./useWorkMapKpiPins";
import { compareIds } from "@/routes/paths";

export function useCompanyKpiPinning(context: CompanyQueryContext, readOnly: boolean) {
  const settingsOptions = scopeCompanyQuery(
    Api.work_maps.getSettingsQueryOptions({ includePinnedKpis: false }),
    context,
  );
  const settings = useQuery({ ...settingsOptions, enabled: () => !readOnly && settingsOptions.enabled() });
  const canEdit = !readOnly && settings.isSuccess && settings.data.canEdit;
  const pinOptions = scopeCompanyQuery(Api.work_maps.getKpiPinsQueryOptions({}), context);
  const pins = useQuery({ ...pinOptions, enabled: () => canEdit && pinOptions.enabled() });
  const { optimisticData, savePin } = useSaveWorkMapKpiPins({}, pins.data);

  if (readOnly || !settingsOptions.enabled()) return {};
  if (settings.isError) return { retryPins: () => void settings.refetch() };
  if (!canEdit) return {};
  if (pins.isLoadingError) return { retryPins: () => void pins.refetch() };
  if (!optimisticData) return {};

  const optimisticPins = optimisticData.kpis;
  const isPinned = (id: string) => optimisticPins.some((pin) => compareIds(pin.id, id));
  const full = optimisticPins.length >= optimisticData.pinLimit;

  const pinning = {
    isPinned,
    full,
    count: optimisticPins.length,
    toggle(kpi: WorkMapKpi) {
      if (isPinned(kpi.id)) savePin({ action: "unpin", kpi });
      else if (!full) savePin({ action: "pin", kpi });
    },
  };
  return { pinning };
}
