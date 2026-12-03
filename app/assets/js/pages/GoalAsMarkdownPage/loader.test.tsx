/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React, { act } from "react";
import { createRoot } from "react-dom/client";
import { QueryClientProvider } from "@tanstack/react-query";
import axios from "axios";
import { fetchCompany } from "@/models/companies/companyLayoutQueries";
import Api from "@/api";
import { queryClient } from "@/api/queryClient";
import * as Pages from "@/components/Pages";
import { loader, useLoadedData } from "./loader";

jest.mock("@/routes/useCompanyLoaderData", () => ({ useCompanyLoaderData: () => ({ company: {} }) }));
jest.mock("@/models/companies/companyLayoutQueries", () => ({ fetchCompany: jest.fn(async () => ({})) }));
jest.mock("axios");
jest.mock("turboui", () => ({}));
jest.mock("@/components/Pages", () => ({ useLoadedData: jest.fn() }));

beforeEach(() => {
  (globalThis as { IS_REACT_ACT_ENVIRONMENT?: boolean }).IS_REACT_ACT_ENVIRONMENT = true;
  Api.default.setBasePath("/api/v2");
  Api.default.setHeaders({ "x-company-id": "company-1" });
  queryClient.clear();
  jest.clearAllMocks();
});
afterEach(() => queryClient.clear());

async function readLoadedData(inputs: Awaited<ReturnType<typeof loader>>) {
  jest.mocked(Pages.useLoadedData).mockReturnValue(inputs);
  let result: ReturnType<typeof useLoadedData> | undefined;
  function Harness() {
    result = useLoadedData();
    return null;
  }
  const root = createRoot(document.createElement("div"));
  try {
    await act(async () =>
      root.render(
        <QueryClientProvider client={queryClient}>
          <Harness />
        </QueryClientProvider>,
      ),
    );
    return result;
  } finally {
    await act(async () => root.unmount());
  }
}

const visit = () => loader({ params: { id: "goal-1" } });

it("prefetches and reads cached data without a duplicate request", async () => {
  jest.mocked(axios.get).mockResolvedValue({ data: { goal: { id: "goal-1" }, markdown: "# Goal" } });
  const inputs = await visit();
  expect(inputs).not.toHaveProperty("goal");
  const data = await readLoadedData(inputs);
  expect(data?.markdown).toBe("# Goal");
  await visit();
  expect(axios.get).toHaveBeenCalledTimes(1);
  expect(inputs.queryInput.includeSpace).toBe(true);
});

it("selects the Markdown target set using the company Work Map flag", async () => {
  jest.mocked(axios.get)
    .mockResolvedValueOnce({ data: { markdown: "Manual only" } })
    .mockResolvedValueOnce({ data: { markdown: "Includes measured targets" } });
  expect((await visit()).queryInput.includeKpiTargets).toBe(false);
  jest.mocked(fetchCompany).mockResolvedValueOnce({
    __typename: "company",
    id: "company-1",
    name: "Acme",
    setupCompleted: true,
    enabledExperimentalFeatures: ["work_map_v2"],
  });
  const flaggedInputs = await visit();
  expect(flaggedInputs.queryInput.includeKpiTargets).toBe(true);
  // A still-mounted page must use the current company flag after a rollback.
  expect((await readLoadedData(flaggedInputs))?.markdown).toBe("Manual only");
  expect(axios.get).toHaveBeenCalledTimes(2);
});

it("fetches fresh data after invalidation and re-entry", async () => {
  jest.mocked(axios.get).mockResolvedValue({ data: { goal: { id: "goal-1" }, markdown: "# Goal" } });
  await visit();
  await queryClient.invalidateQueries({ queryKey: Api.goals.getQueryKeyPrefix() });
  await visit();
  expect(axios.get).toHaveBeenCalledTimes(2);
});

it("rejects missing required data", async () => {
  jest.mocked(axios.get).mockResolvedValue({ data: {} });
  const error = jest.spyOn(console, "error").mockImplementation(() => {});
  try {
    await expect(readLoadedData(await visit())).rejects.toThrow(/unavailable/);
  } finally {
    error.mockRestore();
  }
});
