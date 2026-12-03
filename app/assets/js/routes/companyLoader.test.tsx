/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React from "react";
import axios from "axios";
import Api from "@/api";
import * as Socket from "@/api/socket";
import { queryClient } from "@/api/queryClient";
import { QueryClientProvider, focusManager } from "@tanstack/react-query";
import { useLoaderData, useRouteLoaderData } from "react-router";
import { act, renderHook, waitFor } from "@/__tests__/renderHook";
import { createRoot } from "react-dom/client";
import { CompanyDataBoundary } from "./useCompanyLoaderData";
import { loader as homeLoader, useLoadedData as useHomeData } from "@/pages/HomePage/loader";
import { loader as lobbyLoader } from "@/pages/LobbyPage/loader";
import { clearCompanyContext } from "./clearCompanyContext";
import { checkAuth } from "./pageRoute";
import { companyLoader } from "./companyLoader";
import { useCompanyLoaderData } from "./useCompanyLoaderData";

jest.mock("axios");
jest.mock("@/api/staleClient", () => ({ handleStaleClientError: jest.fn() }));
jest.mock("@/api/socket", () => ({ setHeaders: jest.fn() }));
jest.mock("./pageRoute", () => ({ checkAuth: jest.fn() }));
jest.mock("react-router", () => ({ useLoaderData: jest.fn(), useRouteLoaderData: jest.fn() }));
jest.mock("turboui", () => ({ ContentListSkeleton: () => <div role="status" /> }));
const wrapper = ({ children }: React.PropsWithChildren) => (
  <QueryClientProvider client={queryClient}>{children}</QueryClientProvider>
);
const load = (companyId = "company") => companyLoader({ params: { companyId } });
function respond(url: string, companyId = "company") {
  if (url.endsWith("/companies/get")) return { company: { id: `canonical-${companyId}`, name: companyId } };
  if (url.endsWith("/count_by_access_level")) return { count: 1 };
  if (url.endsWith("/list_active")) return { messages: [{ id: "message" }] };
  return { accessState: { status: "active" } };
}
beforeEach(() => {
  queryClient.clear();
  jest.resetAllMocks();
  window.appConfig = { billingEnabled: true } as typeof window.appConfig;
  Api.default.setBasePath("/api/v2");
  Api.default.setHeaders({});
  jest.mocked(axios.get).mockImplementation(async (url, config) => ({
    data: respond(url, config?.headers?.["x-company-id"] as string),
  }));
});
afterEach(() => {
  queryClient.clear();
  focusManager.setFocused(undefined);
});

it("prefetches once across concurrent loads, route reentry, and mounting", async () => {
  const [inputs] = await Promise.all([load(), load()]);
  expect(inputs).toMatchObject({ companyId: "canonical-company" });
  expect(inputs).not.toHaveProperty("company");
  expect(Socket.setHeaders).toHaveBeenCalledWith({ "x-company-id": "company" });
  jest.mocked(useRouteLoaderData).mockReturnValue(inputs);
  const { result } = renderHook(useCompanyLoaderData, { initialProps: undefined, wrapper });
  await load();
  expect(axios.get).toHaveBeenCalledTimes(4);
  expect(result.current.company.name).toBe("company");
  expect(result.current.canAddProject).toBe(true);
  expect(result.current.canAddGoal).toBe(true);
  expect(result.current.siteMessages).toEqual([{ id: "message" }]);
});

it.each(["company", "spaces"])(
  "defers company consumers until an evicted required %s query recovers",
  async (missing) => {
    jest.mocked(useRouteLoaderData).mockReturnValue(await load());
    queryClient.removeQueries({
      queryKey:
        missing === "company" ? Api.companies.getQueryKeyPrefix() : Api.spaces.countByAccessLevelQueryKeyPrefix(),
    });
    let resolveCompany: (response: unknown) => void = () => {
      throw new Error("Request not started");
    };
    jest.mocked(axios.get).mockImplementation(
      () =>
        new Promise((resolve) => {
          resolveCompany = resolve;
        }),
    );
    const container = document.createElement("div");
    const root = createRoot(container);
    function Consumers() {
      const { company, canAddProject } = useCompanyLoaderData();
      return (
        <div data-test-id="company-navigation" data-can-add={canAddProject}>
          {company.name}
        </div>
      );
    }
    try {
      act(() =>
        root.render(
          <QueryClientProvider client={queryClient}>
            <CompanyDataBoundary>
              <Consumers />
            </CompanyDataBoundary>
          </QueryClientProvider>,
        ),
      );
      expect(container.querySelector('[role="status"]')).not.toBeNull();
      expect(container.querySelector('[data-test-id="company-navigation"]')).toBeNull();
      await act(async () =>
        resolveCompany({ data: respond(missing === "company" ? "/companies/get" : "/count_by_access_level") }),
      );
      await waitFor(() =>
        expect(container.querySelector('[data-test-id="company-navigation"]')?.textContent).toBe("company"),
      );
      expect(container.querySelector('[role="status"]')).toBeNull();
      expect(container.querySelector('[data-test-id="company-navigation"]')?.getAttribute("data-can-add")).toBe("true");
    } finally {
      act(() => root.unmount());
    }
  },
);

it("observes invalidated company names and creation permissions", async () => {
  jest.mocked(useRouteLoaderData).mockReturnValue(await load());
  const { result } = renderHook(useCompanyLoaderData, { initialProps: undefined, wrapper });
  jest.mocked(axios.get).mockImplementation(async (url) => ({
    data: url.endsWith("/companies/get") ? { company: { id: "canonical-company", name: "Renamed" } } : { count: 0 },
  }));
  await act(async () => {
    await Promise.all([
      queryClient.invalidateQueries({ queryKey: Api.companies.getQueryKeyPrefix() }),
      queryClient.invalidateQueries({ queryKey: Api.spaces.countByAccessLevelQueryKeyPrefix() }),
    ]);
  });
  await waitFor(() => expect(result.current.company.name).toBe("Renamed"));
  expect(result.current.canAddProject).toBe(false);
  expect(result.current.canAddGoal).toBe(false);
});

it("keeps the home page's cached data when navigating from an old company name", async () => {
  const company = { id: "my-demo-0b0k", name: "My Demo", setupCompleted: true };
  jest.mocked(axios.get).mockImplementation(async (url) => ({
    data: url.endsWith("/companies/get") ? { company } : url.endsWith("/spaces/list") ? { spaces: [] } : respond(url),
  }));
  const inputs = await load("demo-1-0b0k");
  jest.mocked(useLoaderData).mockReturnValue(await homeLoader());
  const { result, rerender } = renderHook(useHomeData, { initialProps: undefined, wrapper });
  expect(result.current?.company).toEqual(company);
  jest.mocked(axios.get).mockClear();

  await act(async () => {
    await load(company.id);
  });
  rerender(undefined);

  expect(result.current?.company).toEqual(company);
  expect(result.current?.spaces).toEqual([]);
  expect(inputs.companyId).toBe(company.id);
  expect(Api.default.getHeaders()).toEqual({ "x-company-id": "0b0k" });
  expect(Socket.setHeaders).toHaveBeenLastCalledWith({ "x-company-id": "0b0k" });
  expect(axios.get).not.toHaveBeenCalled();
});

it("keeps the outgoing home data while company selection loads after clearing headers", async () => {
  const company = { id: "canonical-company", name: "Company", setupCompleted: true };
  let resolveCompanies: (response: unknown) => void = () => {
    throw new Error("Company list request not started");
  };
  jest.mocked(axios.get).mockImplementation(async (url) => {
    if (url.endsWith("/companies/get")) return { data: { company } };
    if (url.endsWith("/spaces/list")) return { data: { spaces: [] } };
    if (url.endsWith("/get_account")) return { data: { account: { fullName: "Ana Silva" } } };
    if (url.endsWith("/companies/list")) {
      return new Promise((resolve) => {
        resolveCompanies = resolve;
      });
    }
    return { data: respond(url) };
  });
  await load();
  jest.mocked(useLoaderData).mockReturnValue(await homeLoader());
  const { result, rerender } = renderHook(useHomeData, { initialProps: undefined, wrapper });
  const oldKey = Api.companies.getQueryKey({ includeOwners: true, includeAdmins: true, includePermissions: true });
  expect(result.current?.company).toEqual(company);

  clearCompanyContext();
  const destination = lobbyLoader();
  const outgoingReads = jest.mocked(axios.get).mock.calls.length;
  await act(async () => {
    await queryClient.invalidateQueries({ queryKey: oldKey });
    focusManager.setFocused(false);
    focusManager.setFocused(true);
  });
  rerender(undefined);
  expect(result.current?.company).toEqual(company);
  expect(jest.mocked(axios.get).mock.calls).toHaveLength(outgoingReads);
  expect(Api.default.getHeaders()).toEqual({});
  expect(Socket.setHeaders).toHaveBeenLastCalledWith({});

  resolveCompanies({ data: { companies: [{ id: "destination" }, { id: "another" }] } });
  await expect(destination).resolves.toMatchObject({ context: { headers: {} } });
});

it("skips billing entirely when disabled", async () => {
  window.appConfig.billingEnabled = false;
  jest.mocked(useRouteLoaderData).mockReturnValue(await load());
  const { result } = renderHook(useCompanyLoaderData, { initialProps: undefined, wrapper });
  expect(result.current.billingAccessState).toBeNull();
  expect(axios.get).toHaveBeenCalledTimes(3);
});

it("tolerates optional failures without caching fabricated responses and recovers", async () => {
  jest.mocked(axios.get).mockImplementation(async (url) => {
    if (url.endsWith("/list_active") || url.endsWith("/get_access_state")) throw new Error("offline");
    return { data: respond(url) };
  });
  jest.mocked(useRouteLoaderData).mockReturnValue(await load());
  const { result } = renderHook(useCompanyLoaderData, { initialProps: undefined, wrapper });
  expect(result.current.siteMessages).toEqual([]);
  expect(result.current.billingAccessState).toBeNull();
  expect(queryClient.getQueryData(Api.site_messages.listActiveQueryKey({}))).toBeUndefined();
  expect(queryClient.getQueryData(Api.billing.getAccessStateQueryKey({}))).toBeUndefined();
  jest.mocked(axios.get).mockImplementation(async (url) => ({ data: respond(url) }));
  await act(async () => {
    await load();
  });
  await waitFor(() => expect(result.current.siteMessages).toEqual([{ id: "message" }]));
  expect(result.current.billingAccessState).toEqual({ status: "active" });
});

it.each(["/companies/get", "/count_by_access_level"])("propagates required failures from %s", async (endpoint) => {
  jest.mocked(axios.get).mockImplementation(async (url) => {
    if (url.endsWith(endpoint)) throw { status: 500 };
    return { data: respond(url) };
  });
  await expect(load()).rejects.toMatchObject({ status: 500 });
});

it("normalizes invalid company errors to 404", async () => {
  jest.mocked(axios.get).mockRejectedValue({ status: 400 });
  await expect(load()).rejects.toMatchObject({ status: 404 });
});

it("checks authentication before changing headers or requesting data", async () => {
  jest.mocked(checkAuth).mockImplementation(() => {
    throw new Error("unauthorized");
  });
  await expect(load()).rejects.toThrow("unauthorized");
  expect(Socket.setHeaders).not.toHaveBeenCalled();
  expect(Api.default.getHeaders()).toEqual({});
  expect(axios.get).not.toHaveBeenCalled();
});

it("keeps the outgoing company's data and suppresses its reads after headers change", async () => {
  jest.mocked(useRouteLoaderData).mockReturnValue(await load());
  const key = Api.companies.getQueryKey({ includeOwners: true, includePermissions: true });
  const { result, rerender } = renderHook(useCompanyLoaderData, { initialProps: undefined, wrapper });
  Api.default.setHeaders({ "x-company-id": "other" });
  // Invalidation/focus can happen before React renders the new route.
  await act(async () => {
    await queryClient.invalidateQueries({ queryKey: key });
    focusManager.setFocused(false);
    focusManager.setFocused(true);
  });
  rerender(undefined);
  expect(result.current.company.name).toBe("company");
  expect(axios.get).toHaveBeenCalledTimes(4);
  const destination = await load("other");
  jest.mocked(useRouteLoaderData).mockReturnValue(destination);
  rerender(undefined);
  expect(result.current.company.name).toBe("other");
  expect(queryClient.getQueryData(key)).toMatchObject({ company: { name: "company" } });
  expect(axios.get).toHaveBeenCalledTimes(8);
});

it("does not fetch the interrupted company's billing under new headers", async () => {
  let resolveCompany: (response: unknown) => void = () => {
    throw new Error("Request not started");
  };
  jest.mocked(axios.get).mockImplementation(async (url, config) => {
    const companyId = config?.headers?.["x-company-id"] as string;
    if (url.endsWith("/companies/get") && companyId === "company") {
      return new Promise((resolve) => {
        resolveCompany = resolve;
      });
    }
    return { data: respond(url, companyId) };
  });
  const interrupted = load();
  await load("destination");
  resolveCompany({ data: respond("/companies/get", "company") });
  const inputs = await interrupted;
  expect(inputs.companyId).toBe("canonical-company");
  const billingRequests = jest.mocked(axios.get).mock.calls.filter(([url]) => url.endsWith("/get_access_state"));
  expect(billingRequests).toHaveLength(1);
  expect(billingRequests[0]?.[1]?.headers).toEqual({ "x-company-id": "destination" });
});
