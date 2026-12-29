import * as AdminApi from "@/ee/admin_api";
import { useLoadedQuery } from "@/api/queryClient";
import { assertPresent } from "@/utils/assertions";
import * as Pages from "@/components/Pages";

export async function loader() {
  const queryInput = {};
  await Promise.all([AdminApi.getEmailSettingsQuery(queryInput), AdminApi.getSecurityAlertSettingsQuery(queryInput)]);

  return { queryInput };
}

export function useLoadedData() {
  const { queryInput } = Pages.useLoadedData<Awaited<ReturnType<typeof loader>>>();
  const { data } = useLoadedQuery(AdminApi.getEmailSettingsQueryOptions(queryInput));
  const { data: securityAlerts } = useLoadedQuery(AdminApi.getSecurityAlertSettingsQueryOptions(queryInput));
  assertPresent(securityAlerts, "Security alert settings are unavailable");

  return { emailSettings: data?.emailSettings ?? null, securityAlerts };
}
