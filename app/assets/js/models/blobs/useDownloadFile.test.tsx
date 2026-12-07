/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React from "react";
import { onlineManager, QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { showErrorToast } from "turboui";
import { applyLanguage } from "@/i18n";
import { act, renderHook, waitFor } from "@/__tests__/renderHook";
import { downloadFile } from "./downloadFile";
import { useDownloadFile } from "./useDownloadFile";

jest.mock("./downloadFile", () => ({ downloadFile: jest.fn() }));
jest.mock("turboui", () => ({ showErrorToast: jest.fn() }));

it("settles after failure, clears the error on retry, and reports a translated error once", async () => {
  const client = new QueryClient();
  const failure = new Error("Network unavailable");
  let rejectTransfer: (error: Error) => void = () => {};
  let resolveTransfer: () => void = () => {};
  jest
    .mocked(downloadFile)
    .mockImplementationOnce(() => new Promise<void>((_, reject) => (rejectTransfer = reject)))
    .mockImplementationOnce(() => new Promise<void>((resolve) => (resolveTransfer = resolve)));
  await applyLanguage("es");

  try {
    const { result } = renderHook(() => useDownloadFile("/blobs/file-1", "report.pdf"), {
      initialProps: undefined,
      wrapper: ({ children }) => <QueryClientProvider client={client}>{children}</QueryClientProvider>,
    });

    act(() => result.current[0]());
    await waitFor(() => expect(result.current[1].loading).toBe(true));
    await act(async () => rejectTransfer(failure));
    await waitFor(() => expect(result.current[1].loading).toBe(false));
    expect(result.current[1].error).toBe(failure);
    expect(showErrorToast).toHaveBeenCalledTimes(1);
    expect(showErrorToast).toHaveBeenCalledWith("Descarga fallida", "Inténtalo de nuevo.");

    act(() => result.current[0]());
    await waitFor(() => expect(result.current[1].loading).toBe(true));
    expect(result.current[1].error).toBeNull();
    await act(async () => resolveTransfer());
    await waitFor(() => expect(result.current[1].loading).toBe(false));
    expect(result.current[1].error).toBeNull();
    expect(showErrorToast).toHaveBeenCalledTimes(1);
    expect(downloadFile).toHaveBeenNthCalledWith(
      2,
      { fileUrl: "/blobs/file-1", fileName: "report.pdf" },
      expect.anything(),
    );
  } finally {
    await applyLanguage("en");
    client.clear();
    jest.clearAllMocks();
  }
});

it("reports a failed download while offline", async () => {
  const client = new QueryClient();
  const wasOnline = onlineManager.isOnline();
  const failure = new Error("Network unavailable");
  jest.mocked(downloadFile).mockRejectedValueOnce(failure);
  onlineManager.setOnline(false);

  try {
    const { result } = renderHook(() => useDownloadFile("/blobs/file-1", "report.pdf"), {
      initialProps: undefined,
      wrapper: ({ children }) => <QueryClientProvider client={client}>{children}</QueryClientProvider>,
    });

    act(() => result.current[0]());
    await waitFor(() => expect(result.current[1].error).toBe(failure));
    expect(result.current[1].loading).toBe(false);
    expect(downloadFile).toHaveBeenCalledTimes(1);
    expect(showErrorToast).toHaveBeenCalledTimes(1);
  } finally {
    client.clear();
    onlineManager.setOnline(wasOnline);
    jest.resetAllMocks();
  }
});
