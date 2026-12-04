import Api from "@/api";
import { queryClient, useLoadedQuery } from "@/api/queryClient";
import * as Pages from "@/components/Pages";
import {
  captureCompanyQueryContext,
  isCurrentContext,
  scopeCompanyQuery,
} from "@/models/companies/companyQueryContext";
import { assertPresent } from "@/utils/assertions";

export async function loader() {
  const context = captureCompanyQueryContext();
  const companyInput = { includeOwners: true, includeAdmins: true, includePermissions: true };
  const spacesInput = { includeAccessLevels: true };
  const companyQuery = scopeCompanyQuery(Api.companies.getQueryOptions(companyInput), context);
  const spacesQuery = scopeCompanyQuery(Api.spaces.listQueryOptions(spacesInput), context);

  const [{ company }] = await Promise.all([
    queryClient.fetchQuery({ ...companyQuery, staleTime: Infinity }),
    queryClient.fetchQuery({ ...spacesQuery, staleTime: Infinity }),
  ]);
  const workMapInput = company.setupCompleted ? null : {};

  if (workMapInput && isCurrentContext(context)) {
    const workMapQuery = scopeCompanyQuery(Api.companies.getWorkMapQueryOptions(workMapInput), context);
    await queryClient.fetchQuery({ ...workMapQuery, staleTime: Infinity });
  }

  return { context, companyInput, spacesInput, workMapInput };
}

type LoaderResult = Awaited<ReturnType<typeof loader>>;

export function useLoadedData() {
  const { context, companyInput, spacesInput, workMapInput } = Pages.useLoadedData<LoaderResult>();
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
    company,
    spaces,
    adminIds: (company.admins ?? []).map((person) => person.id),
    ownerIds: (company.owners ?? []).map((person) => person.id),
    hasWorkItems: workMapInput !== null && (workMapQuery.data?.workMap.length ?? 0) > 0,
  };
}
