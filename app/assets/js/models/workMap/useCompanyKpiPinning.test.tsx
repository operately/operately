/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React from "react";
import axios from "axios";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import Api from "@/api";
import { act, renderHook, waitFor } from "@/__tests__/renderHook";
import { captureCompanyQueryContext } from "@/models/companies/companyQueryContext";
import { useCompanyKpiPinning } from "./useCompanyKpiPinning";

jest.mock("axios");
jest.mock("@/api/staleClient", () => ({ handleStaleClientError: jest.fn() }));
jest.mock("turboui", () => ({}));
jest.mock("react-i18next", () => ({ useTranslation: () => ({ t: (key: string) => key }) }));

it.each(["get_settings", "get_kpi_pins"])("restores pin controls after retrying %s", async (endpoint) => {
  Api.default.setBasePath("/api/v2");
  Api.default.setHeaders({ "x-company-id": "company" });
  const context = captureCompanyQueryContext();
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  let offline = true;
  const requests = jest.mocked(axios.get).mockImplementation(async (url) => {
    if (offline && url.endsWith("/" + endpoint)) throw new Error("Offline");
    return url.endsWith("/get_settings")
      ? { data: { can_edit: true } }
      : { data: { kpis: [], latest_kpis: [], pin_limit: 3, has_kpis: true } };
  });
  const wrapper = ({ children }: React.PropsWithChildren) => (
    <QueryClientProvider client={client}>{children}</QueryClientProvider>
  );
  const { result, unmount } = renderHook(() => useCompanyKpiPinning(context, false), {
    wrapper,
    initialProps: undefined,
  });

  await waitFor(() => expect(result.current.retryPins).toBeDefined());
  expect(result.current.pinning).toBeUndefined();
  requests.mockClear();
  offline = false;
  act(() => result.current.retryPins?.());
  await waitFor(() => expect(result.current.pinning?.count).toBe(0));
  expect(requests.mock.calls[0]?.[0]).toBe("/api/v2/work_maps/" + endpoint);
  expect(result.current.retryPins).toBeUndefined();
  unmount();
  client.clear();
});
