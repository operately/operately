import Api from "@/api";
import { QueryClient } from "@tanstack/react-query";
import { invalidateKpiQueries, invalidateKpiReadingQueries } from "./kpiLifecycle";

describe("KPI lifecycle queries", () => {
  beforeAll(() => {
    Api.default.setBasePath("/api/v2");
    Api.default.setHeaders({ "x-company-id": "company-1" });
  });

  it("invalidates KPI detail and list queries", async () => {
    const queryClient = createQueryClient();
    const getKpiKey = Api.kpis.getKpiQueryKey({ kpiId: "kpi-1" });
    const listKpisKey = Api.kpis.listKpisQueryKey({ spaceId: "space-1" });
    const indexKey = Api.kpis.listCompanyKpisQueryKey({ spaceId: "space-1", offset: 50 });
    const spacesKey = Api.spaces.getQueryKey({ id: "space-1" });

    [getKpiKey, listKpisKey, indexKey, spacesKey].forEach((queryKey) => {
      queryClient.setQueryData(queryKey, {});
    });

    await invalidateKpiQueries(queryClient);

    expect(queryClient.getQueryState(getKpiKey)?.isInvalidated).toBe(true);
    expect(queryClient.getQueryState(listKpisKey)?.isInvalidated).toBe(true);
    expect(queryClient.getQueryState(indexKey)?.isInvalidated).toBe(true);
    expect(queryClient.getQueryState(spacesKey)?.isInvalidated).toBe(false);
  });

  it("refreshes cached goal and Work Map progress after a KPI reading changes", async () => {
    const client = createQueryClient();
    const keys = [
      Api.goals.getQueryKey({ id: "goal" }),
      Api.companies.getWorkMapQueryKey({}),
      Api.companies.getFlatWorkMapQueryKey({}),
    ];
    keys.forEach((key) => client.setQueryData(key, {}));

    await invalidateKpiReadingQueries(client);

    keys.forEach((key) => expect(client.getQueryState(key)?.isInvalidated).toBe(true));
  });
});

function createQueryClient(): QueryClient {
  return new QueryClient({ defaultOptions: { queries: { retry: false } } });
}
