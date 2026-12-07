/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React from "react";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import axios from "axios";
import Api from "@/api";
import { act, renderHook } from "@/__tests__/renderHook";
import { useKpiTargetEditor } from "./useKpiTargetEditor";

jest.mock("axios");
jest.mock("turboui", () => ({}));

it("keeps a newer draft when the first save finishes, and opens search after Create more", async () => {
  Api.default.setBasePath("/api/v2");
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  jest.mocked(axios.get).mockResolvedValue({ data: { kpi: { id: "first" } } });
  const { result, unmount } = renderHook(() => useKpiTargetEditor("goal", true), {
    initialProps: {},
    wrapper: ({ children }) => <QueryClientProvider client={client}>{children}</QueryClientProvider>,
  });
  const inputs = { name: "Teams", baselineEntryId: "reading", percentageChange: 20 };
  let finish: () => void = () => {};
  const pending = new Promise((resolve) => {
    finish = () => resolve({ data: { success: true, target_id: "target" } });
  });
  jest
    .mocked(axios.post)
    .mockReturnValueOnce(pending)
    .mockResolvedValue({ data: { success: true, target_id: "next" } });
  try {
    act(() => result.current?.open({ id: "first", name: "Teams" }));
    const firstSave = result.current?.save(inputs, true);
    act(() => result.current?.open({ id: "second", name: "Customers" }));
    await act(async () => {
      finish();
      await firstSave;
    });
    expect(result.current?.selection?.source.id).toBe("second");
    expect(result.current?.picker).toBeNull();

    await act(async () => {
      await result.current?.save({ name: "Customers", baselineEntryId: "other", targetValue: 12 }, true);
    });
    expect(result.current?.selection).toBeNull();
    expect(result.current?.picker).toMatchObject({ query: "", offset: 0 });
  } finally {
    unmount();
    client.clear();
  }
});
