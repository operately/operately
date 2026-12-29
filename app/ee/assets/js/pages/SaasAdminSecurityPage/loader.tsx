import * as AdminApi from "@/ee/admin_api";
import { useLoadedQuery } from "@/api/queryClient";
import { assertPresent } from "@/utils/assertions";
import * as Pages from "@/components/Pages";

export async function loader() {
  const queryInput = {};
  // A denied page visit must not count as two denied admin operations.
  await AdminApi.getSecurityAlertSettingsQuery(queryInput);
  await AdminApi.getSecurityLimitsQuery(queryInput);

  return { queryInput };
}

export function useLoadedData() {
  const { queryInput } = Pages.useLoadedData<Awaited<ReturnType<typeof loader>>>();
  const { data: securityAlerts } = useLoadedQuery(AdminApi.getSecurityAlertSettingsQueryOptions(queryInput));
  const { data: securityLimits } = useLoadedQuery(AdminApi.getSecurityLimitsQueryOptions(queryInput));
  assertPresent(securityLimits, "Security limits are unavailable");
  assertPresent(securityAlerts, "Security alert settings are unavailable");

  return { securityAlerts, limits: securityLimits.limits };
}
