/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React from "react";
import axios from "axios";
import Api from "@/api";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { act, renderHook, waitFor } from "@/__tests__/renderHook";
import * as Signals from "@/signals";
import { useUnreadCount } from "./useUnreadCount";

jest.mock("axios");
const realAxios = jest.requireActual<typeof import("axios")>("axios");
const { AxiosError, CanceledError } = realAxios;
jest.mock("turboui", () => ({}));
jest.mock("@/signals", () => ({
  useAssignmentsCount: jest.fn(),
  useUnreadNotificationCount: jest.fn(),
  useNotificationRefreshSignal: jest.fn(),
}));

it.each(["server", "local"])(
  "refreshes the count and invalidates the inactive page list on a %s signal",
  async (source) => {
    jest.clearAllMocks();
    Api.default.setBasePath("/api/v2");
    Api.default.setHeaders({ "x-company-id": "company1" });
    const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
    const listKey = Api.notifications.listQueryKey({ page: 1, perPage: 100 });
    const unrelated = Api.spaces.listQueryKey({});
    client.setQueryData(listKey, {});
    client.setQueryData(unrelated, {});
    jest.mocked(axios.get).mockResolvedValue({ data: { unread: 2 } });
    const wrapper = ({ children }: React.PropsWithChildren) => (
      <QueryClientProvider client={client}>{children}</QueryClientProvider>
    );
    const { result, unmount } = renderHook(useUnreadCount, { initialProps: undefined, wrapper });
    try {
      await waitFor(() => expect(result.current).toBe(2));
      jest.mocked(axios.get).mockResolvedValue({ data: { unread: 3 } });
      const callback =
        source === "server"
          ? jest.mocked(Signals.useUnreadNotificationCount).mock.calls.at(-1)?.[0]
          : jest.mocked(Signals.useNotificationRefreshSignal).mock.calls.at(-1)?.[0];
      if (!callback) throw new Error("Refresh callback is unavailable");
      act(() => callback());
      await waitFor(() => expect(result.current).toBe(3));
      expect(client.getQueryState(listKey)?.isInvalidated).toBe(true);
      expect(client.getQueryState(unrelated)?.isInvalidated).toBe(false);
    } finally {
      unmount();
      client.clear();
    }
  },
);

describe("network recovery", () => {
  let client: QueryClient;

  beforeEach(() => {
    jest.clearAllMocks();
    jest.mocked(axios.get).mockReset();
    jest.mocked(axios.isAxiosError).mockImplementation(realAxios.isAxiosError);
    jest.mocked(axios.isCancel).mockImplementation(realAxios.isCancel);
    jest.useFakeTimers();
    Api.default.setBasePath("/api/v2");
    Api.default.setHeaders({ "x-company-id": "company1" });
    client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  });

  afterEach(() => {
    client.clear();
    jest.useRealTimers();
  });

  function mountCount() {
    const wrapper = ({ children }: React.PropsWithChildren) => (
      <QueryClientProvider client={client}>{children}</QueryClientProvider>
    );
    return renderHook(useUnreadCount, { initialProps: undefined, wrapper });
  }

  async function advance(ms: number) {
    await act(async () => {
      await jest.advanceTimersByTimeAsync(ms);
    });
  }

  function networkError() {
    return new AxiosError("Network Error", AxiosError.ERR_NETWORK);
  }

  it("recovers without a refresh signal and keeps zero before the first success", async () => {
    jest
      .mocked(axios.get)
      .mockRejectedValueOnce(networkError())
      .mockResolvedValue({ data: { unread: 5 } });
    const { result } = mountCount();

    expect(result.current).toBe(0);
    await advance(0);
    await advance(999);
    expect(result.current).toBe(0);
    expect(axios.get).toHaveBeenCalledTimes(1);
    await advance(1);
    expect(axios.get).toHaveBeenCalledTimes(2);
    await advance(1);
    expect(result.current).toBe(5);
  });

  it("keeps the last count through two delayed retries and recovers on a later signal", async () => {
    client.setQueryData(Api.notifications.getUnreadCountQueryKey({}), { unread: 4 });
    jest.mocked(axios.get).mockRejectedValue(networkError());
    const { result } = mountCount();

    await advance(0);
    await advance(999);
    expect(result.current).toBe(4);
    expect(axios.get).toHaveBeenCalledTimes(1);
    await advance(1);
    expect(result.current).toBe(4);
    expect(axios.get).toHaveBeenCalledTimes(2);
    await advance(1999);
    expect(axios.get).toHaveBeenCalledTimes(2);
    await advance(1);
    expect(result.current).toBe(4);
    expect(axios.get).toHaveBeenCalledTimes(3);
    await advance(10_000);
    expect(axios.get).toHaveBeenCalledTimes(3);

    jest.mocked(axios.get).mockResolvedValue({ data: { unread: 6 } });
    const refresh = jest.mocked(Signals.useNotificationRefreshSignal).mock.calls.at(-1)?.[0];
    if (!refresh) throw new Error("Refresh callback is unavailable");
    act(() => refresh());
    await advance(0);
    expect(result.current).toBe(6);
    expect(axios.get).toHaveBeenCalledTimes(4);
  });

  it.each([
    ["cancellation", new CanceledError()],
    [
      "HTTP response",
      Object.assign(new AxiosError("Server error", AxiosError.ERR_BAD_RESPONSE), { response: { status: 503 } }),
    ],
    [
      "network-coded response",
      Object.assign(new AxiosError("Server error", AxiosError.ERR_NETWORK), { response: { status: 503 } }),
    ],
    ["other Axios failure", new AxiosError("Request aborted", AxiosError.ECONNABORTED)],
    ["other error", new Error("Unexpected failure")],
  ])("does not retry %s", async (_description, error) => {
    jest.mocked(axios.get).mockRejectedValue(error);
    const { result } = mountCount();

    await advance(10_000);
    expect(result.current).toBe(0);
    expect(axios.get).toHaveBeenCalledTimes(1);
  });
});
