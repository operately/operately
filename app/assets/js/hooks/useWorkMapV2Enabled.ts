import type { Company } from "@/api";
import { useCompanyLoaderData } from "@/routes/useCompanyLoaderData";

export function workMapV2Enabled(company: Company): boolean {
  return company.enabledExperimentalFeatures?.includes("work_map_v2") ?? false;
}

export function useWorkMapV2Enabled(): boolean {
  return workMapV2Enabled(useCompanyLoaderData().company);
}
