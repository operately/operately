import Api from "@/api";
import { useLoadedQuery } from "@/api/queryClient";
import { captureCompanyQueryContext, isCurrentContext, scopeCompanyQuery } from "./companyQueryContext";
import { assertPresent } from "@/utils/assertions";

export async function prefetchCompanyHome() {
  const context = captureCompanyQueryContext();
  const companyInput = { includeOwners: true, includeAdmins: true, includePermissions: true };
  const spacesInput = { includeAccessLevels: true };
  const [{ company }] = await Promise.all([Api.companies.getQuery(companyInput), Api.spaces.listQuery(spacesInput)]);
  const workMapInput = company.setupCompleted ? null : {};

  if (workMapInput && isCurrentContext(context)) {
    await Api.companies.getWorkMapQuery(workMapInput);
  }

  return { context, companyInput, spacesInput, workMapInput };
}

export type CompanyHomeInputs = Awaited<ReturnType<typeof prefetchCompanyHome>>;

export function useCompanyHomeData({ context, companyInput, spacesInput, workMapInput }: CompanyHomeInputs) {
  const companyQuery = useLoadedQuery(scopeCompanyQuery(Api.companies.getQueryOptions(companyInput), context));
  const spacesQuery = useLoadedQuery(scopeCompanyQuery(Api.spaces.listQueryOptions(spacesInput), context));
  const workMapQuery = useLoadedQuery({
    ...scopeCompanyQuery(Api.companies.getWorkMapQueryOptions(workMapInput ?? {}), context),
    enabled: () => workMapInput !== null && isCurrentContext(context),
  });

  if (companyQuery.isPending || spacesQuery.isPending || (workMapInput !== null && workMapQuery.isPending)) {
    return null;
  }

  const company = companyQuery.data?.company;
  const spaces = spacesQuery.data?.spaces;
  assertPresent(company, "Home company is unavailable");
  assertPresent(spaces, "Home spaces are unavailable");

  return {
    context,
    company,
    spaces,
    adminIds: (company.admins ?? []).map((person) => person.id),
    ownerIds: (company.owners ?? []).map((person) => person.id),
    hasWorkItems: workMapInput !== null && (workMapQuery.data?.workMap.length ?? 0) > 0,
  };
}
