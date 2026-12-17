/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React from "react";
import { QueryClientProvider } from "@tanstack/react-query";
import axios from "axios";
import Api from "@/api";
import { queryClient } from "@/api/queryClient";
import * as Pages from "@/components/Pages";
import { act, renderHook, waitFor } from "@/__tests__/renderHook";
import { loader, useLoadedData } from "./loader";

jest.mock("axios");
jest.mock("turboui", () => ({}));
jest.mock("@/components/Pages", () => ({ useLoadedData: jest.fn() }));

const wrapper = ({ children }: React.PropsWithChildren) => (
  <QueryClientProvider client={queryClient}>{children}</QueryClientProvider>
);

beforeEach(() => {
  queryClient.clear();
  jest.clearAllMocks();
  Api.default.setBasePath("/api/v2");
  Api.default.setHeaders({ "x-company-id": "company1" });
});

afterEach(() => queryClient.clear());

it("reads prefetched records from the cache without a duplicate request", async () => {
  jest
    .mocked(axios.get)
    .mockResolvedValue({ data: { space: { id: "resource1", name: "Space" }, discussions: [], my_drafts: [] } });
  const inputs = await loader({ params: { id: "resource1" } });
  expect(inputs).not.toHaveProperty("space");
  jest.mocked(Pages.useLoadedData).mockReturnValue(inputs);
  const { result } = renderHook(useLoadedData, { initialProps: undefined, wrapper });
  expect(result.current.space.id).toBe("resource1");
  await loader({ params: { id: "resource1" } });
  expect(axios.get).toHaveBeenCalledTimes(2);
});

it("rejects missing required records", async () => {
  jest.mocked(axios.get).mockResolvedValue({ data: {} });
  const inputs = await loader({ params: { id: "resource1" } });
  jest.mocked(Pages.useLoadedData).mockReturnValue(inputs);
  const error = jest.spyOn(console, "error").mockImplementation(() => {});
  try {
    expect(() => renderHook(useLoadedData, { initialProps: undefined, wrapper })).toThrow(/unavailable/);
  } finally {
    error.mockRestore();
  }
});

it("subscribes to refreshed cache data and retains it after a failed background request", async () => {
  jest
    .mocked(axios.get)
    .mockResolvedValue({ data: { space: { id: "resource1", name: "Space" }, discussions: [], my_drafts: [] } });
  const inputs = await loader({ params: { id: "resource1" } });
  jest.mocked(Pages.useLoadedData).mockReturnValue(inputs);
  const { result } = renderHook(useLoadedData, { initialProps: undefined, wrapper });
  const queryKey = Api.spaces.getQueryKey(inputs.spaceInput);
  jest.mocked(axios.get).mockResolvedValue({
    data: {
      space: { id: "resource1", name: "Changed" },
      discussions: [{ id: "discussion1" }],
      my_drafts: [{ id: "draft1" }],
    },
  });
  await act(() => queryClient.invalidateQueries({ queryKey }));
  await waitFor(() => expect(result.current.space.name).toBe("Changed"));

  await act(() =>
    queryClient.invalidateQueries({ queryKey: Api.spaces.listDiscussionsQueryKey(inputs.discussionsInput) }),
  );
  await waitFor(() => expect(result.current.myDrafts).toEqual([{ id: "draft1" }]));
  expect(result.current.discussions).toEqual([{ id: "discussion1" }]);

  jest.mocked(axios.get).mockRejectedValue(new Error("Offline"));
  await act(() => queryClient.invalidateQueries({ queryKey }));
  expect(result.current.space.name).toBe("Changed");
});

it("rejects an unavailable discussion list even when the space is cached", async () => {
  jest.mocked(axios.get).mockResolvedValue({ data: { space: { id: "resource1" } } });
  const inputs = await loader({ params: { id: "resource1" } });
  jest.mocked(Pages.useLoadedData).mockReturnValue(inputs);
  const error = jest.spyOn(console, "error").mockImplementation(() => {});
  try {
    expect(() => renderHook(useLoadedData, { initialProps: undefined, wrapper })).toThrow(
      /Discussions are unavailable/,
    );
  } finally {
    error.mockRestore();
  }
});

it("appends older discussions by cursor, preserves drafts, and reuses the loaded pages on return", async () => {
  jest.mocked(axios.get).mockResolvedValue({
    data: { space: { id: "space1" }, discussions: [{ id: "one" }], my_drafts: [{ id: "draft" }], next_cursor: "older" },
  });
  const inputs = await loader({ params: { id: "space1" } });
  expect(inputs.discussionsInput).toMatchObject({ paginate: true });
  jest.mocked(Pages.useLoadedData).mockReturnValue(inputs);
  const { result, unmount } = renderHook(useLoadedData, { initialProps: undefined, wrapper });
  expect(result.current.pagination.hasNextPage).toBe(true);

  jest.mocked(axios.get).mockRejectedValueOnce(new Error("Offline"));
  await act(async () => {
    await result.current.pagination.onLoadMore();
  });
  await waitFor(() => expect(result.current.pagination.hasError).toBe(true));
  expect(result.current.discussions.map((item) => item.id)).toEqual(["one"]);

  jest
    .mocked(axios.get)
    .mockResolvedValue({ data: { discussions: [{ id: "two" }], my_drafts: [], next_cursor: null } });
  await act(async () => {
    await result.current.pagination.onLoadMore();
  });
  await waitFor(() => expect(result.current.pagination.hasNextPage).toBe(false));
  expect(axios.get).toHaveBeenLastCalledWith(
    "/api/v2/spaces/list_discussions",
    expect.objectContaining({
      params: expect.objectContaining({ space_id: "space1", paginate: true, cursor: "older" }),
    }),
  );
  expect(result.current.myDrafts.map((item) => item.id)).toEqual(["draft"]);
  unmount();

  await loader({ params: { id: "space1" } });
  const returned = renderHook(useLoadedData, { initialProps: undefined, wrapper });
  expect(returned.result.current.discussions.map((item) => item.id)).toEqual(["one", "two"]);
  expect(axios.get).toHaveBeenCalledTimes(4);
});
