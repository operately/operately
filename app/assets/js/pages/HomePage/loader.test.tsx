/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React from "react";
import axios from "axios";
import Api from "@/api";
import { queryClient } from "@/api/queryClient";
import { QueryClientProvider, focusManager } from "@tanstack/react-query";
import * as Pages from "@/components/Pages";
import { clearCompanyContext } from "@/routes/clearCompanyContext";
import { act, renderHook, waitFor } from "@/__tests__/renderHook";
import { loader, useLoadedData } from "./loader";

jest.mock("axios");
jest.mock("react-router", () => ({}));
jest.mock("turboui", () => ({}));
jest.mock("@/components/Pages", () => ({ useLoadedData: jest.fn() }));

const response = {
  company: { id: "company1", name: "Company", setupCompleted: true, owners: [], admins: [] },
  spaces: [],
};
const wrapper = ({ children }: React.PropsWithChildren) => (
  <QueryClientProvider client={queryClient}>{children}</QueryClientProvider>
);
beforeEach(() => {
  queryClient.clear();
  jest.clearAllMocks();
  Api.default.setBasePath("/api/v2");
  Api.default.setHeaders({ "x-company-id": "company1" });
  jest.mocked(axios.get).mockResolvedValue({ data: response });
});
afterEach(() => {
  queryClient.clear();
  focusManager.setFocused(undefined);
});

it.each([true, false])(
  "keeps outgoing home data and observers after headers clear or switch: setup %s",
  async (setupCompleted) => {
    const homeResponse = { ...response, company: { ...response.company, setupCompleted }, workMap: [] };
    jest.mocked(axios.get).mockResolvedValue({ data: homeResponse });
    const inputs = await loader();
    jest.mocked(Pages.useLoadedData).mockReturnValue(inputs);
    const { result, rerender } = renderHook(useLoadedData, { initialProps: undefined, wrapper });
    expect(result.current?.company).toEqual(homeResponse.company);
    const oldKeys = [
      Api.companies.getQueryKey(inputs.companyInput),
      Api.spaces.listQueryKey(inputs.spacesInput),
      Api.companies.getWorkMapQueryKey(inputs.workMapInput ?? {}),
    ];
    jest.mocked(axios.get).mockClear();

    for (const headers of [{}, { "x-company-id": "company2" }]) {
      Api.default.setHeaders(headers);
      await act(async () => {
        await Promise.all(oldKeys.map((queryKey) => queryClient.invalidateQueries({ queryKey })));
        focusManager.setFocused(false);
        focusManager.setFocused(true);
      });
      rerender(undefined);
      expect(result.current?.company).toEqual(homeResponse.company);
      expect(result.current?.spaces).toEqual([]);
      expect(axios.get).not.toHaveBeenCalled();
    }
  },
);

it("reads destination home data only after its loader inputs replace the outgoing inputs", async () => {
  const firstCompany = { ...response.company, name: "First" };
  const secondCompany = { ...response.company, id: "company2", name: "Second" };
  jest.mocked(axios.get).mockImplementation(async (url, config) => {
    const company = config?.headers?.["x-company-id"] === "company2" ? secondCompany : firstCompany;
    return { data: url.endsWith("/companies/get") ? { company } : { spaces: [] } };
  });
  jest.mocked(Pages.useLoadedData).mockReturnValue(await loader());
  const { result, rerender } = renderHook(useLoadedData, { initialProps: undefined, wrapper });
  expect(result.current?.company).toEqual(firstCompany);

  Api.default.setHeaders({ "x-company-id": "company2" });
  rerender(undefined);
  expect(result.current?.company).toEqual(firstCompany);

  jest.mocked(Pages.useLoadedData).mockReturnValue(await loader());
  rerender(undefined);
  expect(result.current?.company).toEqual(secondCompany);
});

it.each(["companies/get", "spaces/list", "companies/get_work_map"])(
  "shows loading feedback for an evicted required %s query and recovers",
  async (endpoint) => {
    const data = { ...response, company: { ...response.company, setupCompleted: false }, workMap: [] };
    jest.mocked(axios.get).mockResolvedValue({ data });
    jest.mocked(Pages.useLoadedData).mockReturnValue(await loader());
    queryClient.removeQueries({
      queryKey: ["operately-api", Api.default.getBasePath(), Api.default.getHeaders(), `/${endpoint}`],
    });
    let resolveRequest: (response: unknown) => void = () => {
      throw new Error("Request not started");
    };
    jest.mocked(axios.get).mockImplementation(async (url) => {
      if (url.endsWith(endpoint)) {
        return new Promise((resolve) => {
          resolveRequest = resolve;
        });
      }
      return { data };
    });
    const { result } = renderHook(useLoadedData, { initialProps: undefined, wrapper });
    expect(result.current).toBeNull();
    await act(async () => resolveRequest({ data }));
    await waitFor(() => expect(result.current?.company).toEqual(data.company));
    expect(result.current?.hasWorkItems).toBe(false);
  },
);

it("does not fetch a delayed setup work map under changed headers", async () => {
  let resolveCompany: (response: unknown) => void = () => {
    throw new Error("Company request not started");
  };
  jest.mocked(axios.get).mockImplementation(async (url) => {
    if (url.endsWith("/companies/get")) {
      return new Promise((resolve) => {
        resolveCompany = resolve;
      });
    }
    return { data: response };
  });
  const pending = loader();
  clearCompanyContext();
  resolveCompany({ data: { company: { ...response.company, setupCompleted: false } } });
  await pending;
  expect(jest.mocked(axios.get).mock.calls.filter(([url]) => url.endsWith("/get_work_map"))).toHaveLength(0);
});

it("reuses prefetched data on mount and route re-entry", async () => {
  const inputs = await loader();
  expect(inputs).not.toHaveProperty("company");
  jest.mocked(Pages.useLoadedData).mockReturnValue(inputs);
  const { result, unmount } = renderHook(useLoadedData, { initialProps: undefined, wrapper });
  expect(result.current?.company).toEqual(response.company);
  unmount();
  await loader();
  renderHook(useLoadedData, { initialProps: undefined, wrapper });
  expect(axios.get).toHaveBeenCalledTimes(2);
});

it("refreshes mounted data after invalidation", async () => {
  jest.mocked(Pages.useLoadedData).mockReturnValue(await loader());
  const { result } = renderHook(useLoadedData, { initialProps: undefined, wrapper });
  const updated = { ...response.company, name: "Renamed" };
  jest.mocked(axios.get).mockResolvedValue({ data: { ...response, company: updated } });
  await act(() => queryClient.invalidateQueries({ queryKey: Api.companies.getQueryKeyPrefix() }));
  await waitFor(() => expect(result.current?.company).toEqual(updated));
});

it.each([{ workMap: [] }, { workMap: [{ id: "project1" }] }])(
  "loads work items during company setup: $workMap",
  async ({ workMap }) => {
    jest
      .mocked(axios.get)
      .mockResolvedValue({ data: { ...response, company: { ...response.company, setupCompleted: false }, workMap } });
    jest.mocked(Pages.useLoadedData).mockReturnValue(await loader());
    const { result } = renderHook(useLoadedData, { initialProps: undefined, wrapper });
    expect(result.current?.hasWorkItems).toBe(workMap.length > 0);
    expect(axios.get).toHaveBeenCalledTimes(3);
  },
);

it("does not load work items for a company that has completed setup", async () => {
  jest.mocked(Pages.useLoadedData).mockReturnValue(await loader());
  const { result } = renderHook(useLoadedData, { initialProps: undefined, wrapper });
  expect(result.current?.hasWorkItems).toBe(false);
  expect(axios.get).not.toHaveBeenCalledWith(expect.stringContaining("get_work_map"), expect.anything());
});

it.each(["companies/get", "spaces/list", "companies/get_work_map"])(
  "preserves loader and observer failures from %s",
  async (endpoint) => {
    const error = Object.assign(new Error("Service unavailable"), { response: { status: 503 } });
    const data = { ...response, company: { ...response.company, setupCompleted: false }, workMap: [] };
    jest.mocked(axios.get).mockResolvedValue({ data });
    const inputs = await loader();
    jest.mocked(Pages.useLoadedData).mockReturnValue(inputs);
    queryClient.clear();
    jest
      .mocked(axios.get)
      .mockImplementation((url) => (url.endsWith(endpoint) ? Promise.reject(error) : Promise.resolve({ data })));
    await expect(loader()).rejects.toBe(error);
    const log = jest.spyOn(console, "error").mockImplementation(() => {});
    try {
      expect(() => renderHook(useLoadedData, { initialProps: undefined, wrapper })).toThrow(
        expect.objectContaining({ response: { status: 503 } }),
      );
    } finally {
      log.mockRestore();
    }
  },
);
