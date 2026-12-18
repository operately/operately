/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React from "react";
import axios from "axios";
import { onlineManager, QueryClientProvider } from "@tanstack/react-query";
import Api from "@/api";
import { queryClient } from "@/api/queryClient";
import { act, renderHook, waitFor } from "@/__tests__/renderHook";
import { useDocumentRecovery } from "./useDocumentRecovery";

jest.mock("axios");
jest.mock("turboui", () => ({}));
jest.mock("@/contexts/CurrentCompanyContext", () => ({ useMe: () => ({ id: "editor-abc" }) }));

const wrapper = ({ children }: React.PropsWithChildren) => (
  <QueryClientProvider client={queryClient}>{children}</QueryClientProvider>
);

beforeEach(() => {
  Api.default.setBasePath("/api/v2");
  Api.default.setHeaders({});
  jest.clearAllMocks();
});
afterEach(() => queryClient.clear());

it("uses the private recovery endpoints and passes through opaque rich text", async () => {
  const snapshot = JSON.stringify({ title: "Plan", content: { type: "doc", content: [] } });
  const updatedAt = "2026-10-15T14:00:00Z";
  jest.mocked(axios.get).mockResolvedValue({ data: { snapshot, revision: "a", updated_at: updatedAt } });
  jest.mocked(axios.post).mockResolvedValue({ data: { revision: "b" } });
  const { result } = renderHook(() => useDocumentRecovery({ documentId: "doc1" }, "1"), {
    initialProps: undefined,
    wrapper,
  });
  await waitFor(() => expect(result.current?.snapshot).toBe(snapshot));
  expect(result.current?.updatedAt).toBe(updatedAt);
  expect(result.current?.key).toContain("abc");
  expect(result.current?.key).toContain("doc1");
  await act(async () => {
    expect(await result.current?.save(snapshot, "a")).toEqual({ revision: "b" });
  });
  expect(axios.post).toHaveBeenCalledTimes(1);
  expect(axios.post).toHaveBeenCalledWith(
    "/api/v2/documents/save_recovery",
    expect.objectContaining({
      document_id: "doc1",
      revision: "a",
      snapshot,
    }),
    expect.anything(),
  );
});

it("allows local recovery if the server is unavailable", async () => {
  jest.mocked(axios.get).mockRejectedValue(new Error("Offline"));
  const { result } = renderHook(() => useDocumentRecovery({ resourceHubId: "name-hub", folderId: "folder" }, "new"), {
    initialProps: undefined,
    wrapper,
  });
  await waitFor(() => expect(result.current?.snapshot).toBeNull());
  expect(result.current?.key).toContain("hub");
  expect(result.current?.key).toContain("folder");
});

it("retries an unavailable recovery on reconnect without unmounting the editor", async () => {
  const get = jest.mocked(axios.get);
  get.mockRejectedValueOnce(new Error("Offline"));
  const { result } = renderHook(() => useDocumentRecovery({ documentId: "doc2" }, "1"), {
    initialProps: undefined,
    wrapper,
  });
  await waitFor(() => expect(result.current?.readFailed).toBe(true));
  let finish: () => void = () => {};
  get.mockImplementationOnce(
    () =>
      new Promise((resolve) => {
        finish = () => resolve({ data: { snapshot: "recovered", revision: "a" } });
      }),
  );
  await act(async () => {
    onlineManager.setOnline(false);
    onlineManager.setOnline(true);
  });
  await waitFor(() => expect(get).toHaveBeenCalledTimes(2));
  expect(result.current?.readFailed).toBe(true);
  await act(async () => finish());
  await waitFor(() =>
    expect(result.current).toMatchObject({ snapshot: "recovered", revision: "a", readFailed: false }),
  );
});

it("fetches the latest copy only when the server rejects a stale revision", async () => {
  const latest = { snapshot: "Other browser", revision: "new" };
  jest.mocked(axios.get).mockResolvedValueOnce({ data: { snapshot: "Initial", revision: "old" } });
  jest.mocked(axios.get).mockResolvedValueOnce({ data: latest });
  jest.mocked(axios.isAxiosError).mockImplementation(jest.requireActual("axios").isAxiosError);
  jest.mocked(axios.post).mockRejectedValueOnce(new Error("Offline"));
  jest.mocked(axios.post).mockRejectedValueOnce({
    isAxiosError: true,
    response: { status: 400, data: { details: { reason: "stale_revision" } } },
  });
  const { result } = renderHook(() => useDocumentRecovery({ documentId: "doc1" }, "1"), {
    initialProps: undefined,
    wrapper,
  });
  await waitFor(() => expect(result.current?.revision).toBe("old"));
  await act(async () => {
    await expect(result.current?.save("Local", "old")).rejects.toThrow("Offline");
    expect(axios.get).toHaveBeenCalledTimes(1);
    await expect(result.current?.save("Local", "old")).resolves.toEqual({ conflict: latest });
  });
});
