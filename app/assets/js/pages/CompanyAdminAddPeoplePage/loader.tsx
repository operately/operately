import { useQuery } from "@tanstack/react-query";
import Api from "@/api";
import { useLoadedQuery } from "@/api/queryClient";
import * as Pages from "@/components/Pages";

export async function loader() {
  const companyInput = { includeOwners: true, includePermissions: true };
  const { company } = await Api.companies.getQuery(companyInput);

  if (!company.permissions?.isAdmin) throw new Response("Not Found", { status: 404 });

  return { companyInput };
}

type LoaderResult = Awaited<ReturnType<typeof loader>>;

export function useLoadedData() {
  const { companyInput } = Pages.useLoadedData<LoaderResult>();
  const { data } = useLoadedQuery(Api.companies.getQueryOptions(companyInput));
  const company = data?.company;
  const delivery = useQuery(Api.invitations.getDeliveryModeQueryOptions({}));

  if (!company) throw new Error("Company administration data is unavailable");
  if (!company.permissions?.isAdmin) throw new Response("Not Found", { status: 404 });

  const mode = delivery.isError ? undefined : delivery.data?.mode;
  const deliveryMode = delivery.isPending ? "loading" : mode === "email" || mode === "manual" ? mode : "unavailable";

  return {
    company,
    ownerIds: (company.owners ?? []).map((owner) => owner.id),
    deliveryMode,
    retryDelivery: () => void delivery.refetch(),
    retryingDelivery: delivery.isFetching && deliveryMode === "unavailable",
  } as const;
}
