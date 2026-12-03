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
jest.mock("@/api/socket", () => ({ setHeaders: jest.fn() }));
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

it("keeps the loaded company and spaces while navigation clears company headers", async () => {
  const spaces = [{ id: "space1", name: "Company space" }];
  jest.mocked(axios.get).mockResolvedValue({ data: { ...response, spaces } });
  const inputs = await loader();
  jest.mocked(Pages.useLoadedData).mockReturnValue(inputs);
  const companyKey = Api.companies.getQueryKey(inputs.companyInput);
  const spacesKey = Api.spaces.listQueryKey(inputs.spacesInput);
  const { result, rerender } = renderHook(useLoadedData, { initialProps: undefined, wrapper });
  jest.mocked(axios.get).mockClear();

  clearCompanyContext();
  await act(async () => {
    await queryClient.invalidateQueries({ queryKey: companyKey });
    await queryClient.invalidateQueries({ queryKey: spacesKey });
    focusManager.setFocused(false);
    focusManager.setFocused(true);
  });
  rerender(undefined);

  expect(result.current.company).toEqual(response.company);
  expect(result.current.spaces).toEqual(spaces);
  expect(queryClient.getQueryData(companyKey)).toEqual({ company: response.company, spaces });
  expect(queryClient.getQueryData(spacesKey)).toEqual({ company: response.company, spaces });
  expect(axios.get).not.toHaveBeenCalled();
});

it("uses the loader's company before first mount and selects the destination after its loader completes", async () => {
  jest.mocked(axios.get).mockImplementation(async (_url, config) => {
    const id = config?.headers?.["x-company-id"];
    return { data: { company: { ...response.company, id, name: String(id) }, spaces: [{ id: `space-${id}` }] } };
  });
  const sourceInputs = await loader();
  const sourceKey = Api.companies.getQueryKey(sourceInputs.companyInput);
  jest.mocked(Pages.useLoadedData).mockReturnValue(sourceInputs);
  Api.default.setHeaders({ "x-company-id": "company2" });
  const { result, unmount } = renderHook(useLoadedData, { initialProps: undefined, wrapper });
  expect(result.current.company.id).toBe("company1");
  expect(result.current.spaces).toEqual([{ id: "space-company1" }]);
  unmount();
  const remount = renderHook(useLoadedData, { initialProps: undefined, wrapper });
  expect(remount.result.current.company.id).toBe("company1");
  expect(axios.get).toHaveBeenCalledTimes(2);
  expect(queryClient.getQueryData(sourceKey)).toMatchObject({ company: { id: "company1" } });

  const destinationInputs = await loader();
  jest.mocked(Pages.useLoadedData).mockReturnValue(destinationInputs);
  remount.rerender(undefined);
  expect(remount.result.current.company.id).toBe("company2");
  expect(remount.result.current.spaces).toEqual([{ id: "space-company2" }]);
  expect(queryClient.getQueryData(sourceKey)).toMatchObject({ company: { id: "company1" } });
});

it("keeps the work-map request on its loader company when headers change between requests", async () => {
  let resolveCompany: (value: { data: unknown }) => void = () => {};
  jest.mocked(axios.get).mockImplementation((url) => {
    if (url.endsWith("/companies/get")) {
      return new Promise((resolve) => {
        resolveCompany = resolve;
      });
    }
    return Promise.resolve({ data: { spaces: [], workMap: [{ id: "project1" }] } });
  });
  const loading = loader();
  await waitFor(() =>
    expect(axios.get).toHaveBeenCalledWith(expect.stringContaining("/companies/get"), expect.anything()),
  );
  Api.default.setHeaders({ "x-company-id": "company2" });
  resolveCompany({ data: { company: { ...response.company, setupCompleted: false } } });
  const inputs = await loading;
  jest.mocked(Pages.useLoadedData).mockReturnValue(inputs);
  const workMapRequest = jest.mocked(axios.get).mock.calls.find(([url]) => url.endsWith("/companies/get_work_map"));
  expect(workMapRequest?.[1]?.headers).toMatchObject({ "x-company-id": "company1" });
  const { result } = renderHook(useLoadedData, { initialProps: undefined, wrapper });
  expect(result.current.hasWorkItems).toBe(true);
});

it("reuses prefetched data on mount and route re-entry", async () => {
  const inputs = await loader();
  expect(inputs).not.toHaveProperty("company");
  jest.mocked(Pages.useLoadedData).mockReturnValue(inputs);
  const { result, unmount } = renderHook(useLoadedData, { initialProps: undefined, wrapper });
  expect(result.current.company).toEqual(response.company);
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
  await waitFor(() => expect(result.current.company).toEqual(updated));
});

it.each([{ workMap: [] }, { workMap: [{ id: "project1" }] }])(
  "loads work items during company setup: $workMap",
  async ({ workMap }) => {
    jest
      .mocked(axios.get)
      .mockResolvedValue({ data: { ...response, company: { ...response.company, setupCompleted: false }, workMap } });
    jest.mocked(Pages.useLoadedData).mockReturnValue(await loader());
    const { result } = renderHook(useLoadedData, { initialProps: undefined, wrapper });
    expect(result.current.hasWorkItems).toBe(workMap.length > 0);
    expect(axios.get).toHaveBeenCalledTimes(3);
  },
);

it("does not load work items for a company that has completed setup", async () => {
  jest.mocked(Pages.useLoadedData).mockReturnValue(await loader());
  const { result } = renderHook(useLoadedData, { initialProps: undefined, wrapper });
  expect(result.current.hasWorkItems).toBe(false);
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
