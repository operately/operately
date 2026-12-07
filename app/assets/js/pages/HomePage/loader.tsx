import * as Pages from "@/components/Pages";
import { prefetchCompanyHome, useCompanyHomeData, type CompanyHomeInputs } from "@/models/companies/companyHomeQueries";

export const loader = prefetchCompanyHome;

export function useLoadedData() {
  return useCompanyHomeData(Pages.useLoadedData<CompanyHomeInputs>());
}
