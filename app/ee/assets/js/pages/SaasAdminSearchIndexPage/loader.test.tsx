/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React from "react";
import axios from "axios";
import * as AdminApi from "@/ee/admin_api";
import { ADMIN_API_BASE_PATH, queryClient } from "@/ee/admin_api/queryClient";
import { QueryClientProvider } from "@tanstack/react-query";
import * as Pages from "@/components/Pages";
import { act, renderHook, waitFor } from "@/__tests__/renderHook";
import { loader, useLoadedData } from "./loader";

jest.mock("axios");
jest.mock("@/api/staleClient", () => ({ handleStaleClientError: jest.fn() }));
jest.mock("@/ee/admin_api/staleClient", () => ({ handleStaleClientError: jest.fn() }));
jest.mock("@/components/Pages", () => ({ useLoadedData: jest.fn() }));
jest.mock("react-router", () => ({ redirect: (location: string) => ({ location }) }));
const wrapper = ({ children }: React.PropsWithChildren) => (
  <QueryClientProvider client={queryClient}>{children}</QueryClientProvider>
);
beforeEach(() => {
  queryClient.clear();
  jest.clearAllMocks();
  AdminApi.default.default.setBasePath(ADMIN_API_BASE_PATH);
  window.appConfig = { billingEnabled: true } as typeof window.appConfig;
});
afterEach(() => queryClient.clear());

it("prefetches query inputs and reuses cached data on mount and reentry", async () => {
  jest.mocked(axios.get).mockResolvedValue({ data: { sources: [] } });
  const inputs = await loader();
  expect(inputs).toEqual({ queryInput: {} });
  jest.mocked(Pages.useLoadedData).mockReturnValue(inputs);
  const { result } = renderHook(useLoadedData, { initialProps: undefined, wrapper });
  expect(result.current).toEqual({ sources: [] });
  await loader();
  expect(axios.get).toHaveBeenCalledTimes(1);
});

it("observes refreshed query data", async () => {
  jest.mocked(axios.get).mockResolvedValue({ data: { sources: [] } });
  jest.mocked(Pages.useLoadedData).mockReturnValue(await loader());
  const { result } = renderHook(useLoadedData, { initialProps: undefined, wrapper });
  const updated = { sources: [{ id: "updated" }] };
  jest.mocked(axios.get).mockResolvedValue({ data: updated });
  await act(() => queryClient.invalidateQueries({ queryKey: AdminApi.getSearchIndexStatusQueryKeyPrefix() }));
  await waitFor(() => expect(result.current.sources).toEqual(updated.sources));
});

it("stops automatic refreshes after the operator loses site admin access", async () => {
  jest.mocked(axios.get).mockResolvedValue({ data: { sources: [] } });
  jest.mocked(Pages.useLoadedData).mockReturnValue(await loader());
  renderHook(useLoadedData, { initialProps: undefined, wrapper });

  jest.mocked(axios.isAxiosError).mockImplementation(jest.requireActual("axios").isAxiosError);
  jest.mocked(axios.get).mockRejectedValue({ isAxiosError: true, response: { status: 401 } });
  const refresh = () => queryClient.invalidateQueries({ queryKey: AdminApi.getSearchIndexStatusQueryKeyPrefix() });

  await act(refresh);
  await act(refresh);
  act(() => queryClient.getQueryCache().onFocus());
  expect(axios.get).toHaveBeenCalledTimes(2);
});
