/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React from "react";
import axios from "axios";
import { QueryClientProvider } from "@tanstack/react-query";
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
  jest.mocked(axios.get).mockResolvedValue({ data: { snapshot, revision: "a" } });
  jest.mocked(axios.post).mockResolvedValue({ data: { revision: "b" } });
  const { result } = renderHook(() => useDocumentRecovery({ documentId: "doc1" }, "1"), {
    initialProps: undefined,
    wrapper,
  });
  await waitFor(() => expect(result.current?.snapshot).toBe(snapshot));
  expect(result.current?.key).toContain("abc");
  expect(result.current?.key).toContain("doc1");
  await act(async () => {
    expect(await result.current?.save(snapshot, "a")).toBe("b");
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
