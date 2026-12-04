import Api from "@/api";
import { queryClient, useLoadedQuery } from "@/api/queryClient";
import * as Pages from "@/components/Pages";
import {
  captureCompanyQueryContext,
  isCurrentContext,
  scopeCompanyQuery,
  type CompanyQueryContext,
} from "@/models/companies/companyQueryContext";

interface HomeQueryInputs {
  context: CompanyQueryContext;
  companyInput: { includeOwners: boolean; includeAdmins: boolean; includePermissions: boolean };
  spacesInput: { includeAccessLevels: boolean };
  workMapInput: Record<string, never> | null;
}

function homeQueryOptions({ context, companyInput, spacesInput, workMapInput }: HomeQueryInputs) {
  return {
    company: scopeCompanyQuery(Api.companies.getQueryOptions(companyInput), context),
    spaces: scopeCompanyQuery(Api.spaces.listQueryOptions(spacesInput), context),
    workMap: {
      ...scopeCompanyQuery(Api.companies.getWorkMapQueryOptions(workMapInput ?? {}), context),
      enabled: () => workMapInput !== null && isCurrentContext(context),
    },
  };
}

export async function loader() {
  const context = captureCompanyQueryContext();
  const companyInput = { includeOwners: true, includeAdmins: true, includePermissions: true };
  const spacesInput = { includeAccessLevels: true };
  const initialOptions = homeQueryOptions({ context, companyInput, spacesInput, workMapInput: null });

  const [{ company }] = await Promise.all([
    queryClient.fetchQuery({ ...initialOptions.company, staleTime: Infinity }),
    queryClient.fetchQuery({ ...initialOptions.spaces, staleTime: Infinity }),
  ]);
  const workMapInput = company.setupCompleted ? null : {};

  if (workMapInput) {
    const { workMap } = homeQueryOptions({ context, companyInput, spacesInput, workMapInput });
    await queryClient.fetchQuery({ ...workMap, staleTime: Infinity });
  }

  return { context, companyInput, spacesInput, workMapInput };
}

type LoaderResult = Awaited<ReturnType<typeof loader>>;

export function useLoadedData() {
  const { context, companyInput, spacesInput, workMapInput } = Pages.useLoadedData<LoaderResult>();
  const options = homeQueryOptions({ context, companyInput, spacesInput, workMapInput });
  const { data: companyData } = useLoadedQuery(options.company);
  const { data: spacesData } = useLoadedQuery(options.spaces);
  const { data: workMapData } = useLoadedQuery(options.workMap);
  const company = companyData?.company;

  if (!company || !spacesData || (workMapInput !== null && !workMapData))
    throw new Error("Home page data is unavailable");

  return {
    company,
    spaces: spacesData.spaces ?? [],
    adminIds: (company.admins ?? []).map((person) => person.id),
    ownerIds: (company.owners ?? []).map((person) => person.id),
    hasWorkItems: workMapInput !== null && (workMapData?.workMap.length ?? 0) > 0,
  };
}
