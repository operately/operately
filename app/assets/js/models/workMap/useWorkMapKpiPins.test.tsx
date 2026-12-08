/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React from "react";
import axios from "axios";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { showErrorToast } from "turboui";
import Api, { type WorkMapKpi } from "@/api";
import { act, renderHook, waitFor } from "@/__tests__/renderHook";
import { useWorkMapKpiPins } from "./useWorkMapKpiPins";

jest.mock("axios");
jest.mock("@/api/staleClient", () => ({ handleStaleClientError: jest.fn() }));
jest.mock("turboui", () => ({
  ...jest.requireActual("../../../../../turboui/src/WorkMapV2/kpiPins"),
  showErrorToast: jest.fn(),
}));
jest.mock("react-i18next", () => ({
  ...jest.requireActual("react-i18next"),
  useTranslation: () => ({ t: (key: string) => key }),
}));

const kpi = (id: string): WorkMapKpi => ({
  __typename: "work_map_kpi",
  id,
  name: id,
  spaceId: "space",
  spaceName: "Space",
  unit: "teams",
  cadence: "weekly",
  value: 1,
  period: null,
  recentValues: [1],
});

function deferred() {
  let resolve = () => {};
  let reject = () => {};
  const promise = new Promise<void>((yes, no) => {
    resolve = yes;
    reject = () => no(new Error("Offline"));
  });
  return { promise, resolve, reject };
}

beforeEach(() => {
  Api.default.setBasePath("/api/v2");
  Api.default.setHeaders({ "x-company-id": "company" });
});

afterEach(() => {
  jest.restoreAllMocks();
  jest.clearAllMocks();
});

it.each([
  { action: "pin", success: true },
  { action: "pin", success: false },
  { action: "unpin", success: false },
] as const)(
  "keeps the next click when the first $action settles with success=$success",
  async ({ action, success }) => {
    const client = new QueryClient();
    const original = kpi("original");
    const first = kpi("first");
    const second = kpi("second");
    const pinsKey = Api.work_maps.getKpiPinsQueryKey({});
    client.setQueryData(pinsKey, { kpis: [original], latestKpis: [first, second], hasKpis: true, pinLimit: 3 });
    const key = Api.kpis.listCompanyKpisQueryKey({ query: "test" });
    const page = {
      pinnedCount: 1,
      totalCount: 3,
      kpis: [original, first, second].map((kpi) => ({ kpi, pinned: kpi === original })),
    };
    client.setQueryData(key, page);
    const a = deferred();
    const b = deferred();
    const send = jest
      .mocked(axios.post)
      .mockImplementationOnce(() => a.promise.then(() => ({ data: { success: true } })))
      .mockImplementationOnce(() => b.promise.then(() => ({ data: { success: true } })));
    const wrapper = ({ children }: React.PropsWithChildren) => (
      <QueryClientProvider client={client}>{children}</QueryClientProvider>
    );
    const { result, unmount, rerender } = renderHook(() => useWorkMapKpiPins({}, false), {
      initialProps: undefined,
      wrapper,
    });
    const displayed = () => result.current.optimisticData?.kpis;
    act(() => {
      result.current.savePin({ action, kpi: action === "pin" ? first : original });
      result.current.savePin({ action: "pin", kpi: second });
    });
    const optimistic = action === "pin" ? [original, first, second] : [second];
    await waitFor(() => expect(displayed()).toEqual(optimistic));
    expect(send).toHaveBeenCalledTimes(1);
    const expected = success ? optimistic : [original, second];
    // A second click queued in this company must finish here even after navigation.
    if (success) Api.default.setHeaders({ "x-company-id": "other" });
    await act(async () => {
      if (success) a.resolve();
      else a.reject();
    });
    await waitFor(() => expect(send).toHaveBeenCalledTimes(2));
    expect(send).toHaveBeenNthCalledWith(
      2,
      "/api/v2/work_maps/save_layout_and_hierarchy",
      {
        pinned_kpi_ids: expected.map((kpi) => kpi.id),
      },
      { headers: { "x-company-id": "company" } },
    );
    Api.default.setHeaders({ "x-company-id": "company" });
    rerender(undefined);
    await waitFor(() => expect(displayed()).toEqual(expected));
    await act(async () => b.resolve());
    await waitFor(() => expect(client.isMutating()).toBe(0));
    expect(displayed()).toEqual(expected);
    expect(showErrorToast).toHaveBeenCalledTimes(success ? 0 : 1);
    expect(client.getQueryData<typeof page>(key)?.pinnedCount).toBe(expected.length);
    expect(client.getQueryState(key)?.isInvalidated).toBe(false);
    unmount();
    client.clear();
  },
);
