/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React from "react";
import { createRoot } from "react-dom/client";
import { QueryClientProvider, focusManager } from "@tanstack/react-query";
import { useLoaderData } from "react-router";
import axios from "axios";
import Api from "@/api";
import { queryClient } from "@/api/queryClient";
import { act, waitFor } from "@/__tests__/renderHook";
import { clearCompanyContext } from "@/routes/clearCompanyContext";
import { loader as lobbyLoader } from "@/pages/LobbyPage/loader";
import Home from ".";
import { loader as homeLoader } from "./loader";

jest.mock("axios");
jest.mock("react-router", () => ({ useLoaderData: jest.fn(), useRouteLoaderData: () => ({ companyId: "company" }) }));
jest.mock("@/contexts/CurrentCompanyContext", () => ({ useMe: () => ({ id: "person", fullName: "Ana Silva" }) }));
jest.mock("@/api/socket", () => ({ setHeaders: jest.fn() }));
jest.mock("@/features/activities", () => ({ DISPLAYED_IN_FEED: ["project_created"] }));
jest.mock("@/features/Feed", () => ({
  ...jest.requireActual("@/features/Feed/useFeedItemsQuery"),
  Feed: ({ items, pagination }) => <button data-activity-id={items[0]?.id} onClick={pagination.onLoadMore} />,
}));
jest.mock("turboui", () => ({
  HomePage: ({ activityFeed }) => activityFeed,
  i18nOptions: jest.requireActual("../../../../../turboui/src/i18nOptions").i18nOptions,
}));
jest.mock("./useHomePagePreloading", () => ({ useHomePagePreloading: jest.fn() }));

it("keeps the outgoing Home feed visible without fetching while company selection loads", async () => {
  (globalThis as { IS_REACT_ACT_ENVIRONMENT?: boolean }).IS_REACT_ACT_ENVIRONMENT = true;
  Api.default.setBasePath("/api/v2");
  Api.default.setHeaders({ "x-company-id": "company" });
  let resolveCompanies: (response: unknown) => void = () => {
    throw new Error("Company list request not started");
  };
  jest.mocked(axios.get).mockImplementation(async (url) => {
    if (url.endsWith("/companies/get")) return { data: { company: { id: "company", setupCompleted: true } } };
    if (url.endsWith("/spaces/list")) return { data: { spaces: [] } };
    if (url.endsWith("/companies/list_activities"))
      return { data: { activities: [{ id: "activity" }], nextCursor: "older" } };
    if (url.endsWith("/get_account")) return { data: { account: { fullName: "Ana Silva" } } };
    if (url.endsWith("/companies/list"))
      return new Promise((resolve) => {
        resolveCompanies = resolve;
      });
    throw new Error(`Unexpected request to ${url}`);
  });

  jest.mocked(useLoaderData).mockReturnValue(await homeLoader());
  const container = document.createElement("div");
  const root = createRoot(container);
  function renderHome() {
    act(() =>
      root.render(
        <QueryClientProvider client={queryClient}>
          <Home.Page />
        </QueryClientProvider>,
      ),
    );
  }
  const feed = () => container.querySelector<HTMLButtonElement>('[data-activity-id="activity"]');
  try {
    renderHome();
    await waitFor(() => expect(feed()).not.toBeNull());
    clearCompanyContext();
    const destination = lobbyLoader();
    jest.mocked(axios.get).mockClear();
    await act(async () => {
      focusManager.setFocused(false);
      focusManager.setFocused(true);
      await queryClient.invalidateQueries();
      feed()?.click();
    });
    renderHome();
    const outgoingFeed = feed();
    resolveCompanies({ data: { companies: [{ id: "destination" }, { id: "another" }] } });
    await expect(destination).resolves.toMatchObject({ context: { headers: {} } });
    expect(axios.get).not.toHaveBeenCalled();
    expect(outgoingFeed).not.toBeNull();
  } finally {
    act(() => root.unmount());
    queryClient.clear();
    focusManager.setFocused(undefined);
  }
});
