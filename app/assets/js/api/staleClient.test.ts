import { handleDynamicImportError, handleStaleClientError, resetStaleClientReloadForTest } from "./staleClient";
import { showErrorToast } from "turboui";

jest.mock("turboui", () => ({
  showErrorToast: jest.fn(),
}));

function createStorageMock() {
  const store = new Map<string, string>();

  return {
    clear: jest.fn(() => store.clear()),
    getItem: jest.fn((key: string) => store.get(key) ?? null),
    removeItem: jest.fn((key: string) => store.delete(key)),
    setItem: jest.fn((key: string, value: string) => store.set(key, value)),
  };
}

function createAxiosError(status: number, version?: string) {
  return {
    isAxiosError: true,
    response: {
      status,
      headers: version ? { "x-operately-version": version } : {},
    },
  };
}

describe("client reload recovery", () => {
  const reload = jest.fn();

  beforeEach(() => {
    jest.useFakeTimers();

    Object.defineProperty(global, "window", {
      configurable: true,
      value: {
        appConfig: { version: "v1" },
        location: {
          href: "https://app.operately.com/company/projects/project?tab=tasks#calendar",
          origin: "https://app.operately.com",
          pathname: "/company/projects/project",
          search: "?tab=tasks",
          hash: "#calendar",
          reload,
        },
        navigator: { onLine: true },
      },
    });

    Object.defineProperty(global, "sessionStorage", {
      configurable: true,
      value: createStorageMock(),
    });

    reload.mockReset();
    jest.mocked(showErrorToast).mockReset();
  });

  afterEach(() => {
    resetStaleClientReloadForTest();
    jest.useRealTimers();
  });

  it("shows a toast and reloads when a stale client receives a 404 from a newer version", () => {
    handleStaleClientError(createAxiosError(404, "v2"));

    expect(showErrorToast).toHaveBeenCalledWith(
      "App updated",
      "This tab is out of date. Reloading to get the latest version...",
    );

    expect(reload).not.toHaveBeenCalled();

    jest.advanceTimersByTime(1500);

    expect(reload).toHaveBeenCalledTimes(1);
  });

  it("ignores 404s from the current version", () => {
    handleStaleClientError(createAxiosError(404, "v1"));

    expect(showErrorToast).not.toHaveBeenCalled();

    jest.advanceTimersByTime(1500);

    expect(reload).not.toHaveBeenCalled();
  });

  it("schedules a reload only once per target version", () => {
    handleStaleClientError(createAxiosError(410, "v2"));
    handleStaleClientError(createAxiosError(410, "v2"));

    expect(showErrorToast).toHaveBeenCalledTimes(1);

    jest.advanceTimersByTime(1500);

    expect(reload).toHaveBeenCalledTimes(1);
  });

  it("does not reload again when the target version is already recorded", () => {
    sessionStorage.setItem("operately.stale-client-reload-version", "v2");

    handleStaleClientError(createAxiosError(404, "v2"));
    jest.advanceTimersByTime(1500);

    expect(showErrorToast).not.toHaveBeenCalled();
    expect(reload).not.toHaveBeenCalled();
  });

  describe("handleDynamicImportError", () => {
    const assetUrl = "https://app.operately.com/assets/Calendar-test.js";
    const importError = () => new TypeError(`Failed to fetch dynamically imported module: ${assetUrl}`);

    it("reloads the current address once for a failed same-origin JavaScript asset", () => {
      const address = window.location.href;

      handleDynamicImportError(importError());
      handleDynamicImportError(importError());
      jest.runOnlyPendingTimers();

      expect(reload).toHaveBeenCalledTimes(1);
      expect(window.location.href).toBe(address);

      resetStaleClientReloadForTest(); // Simulate the next application initialization in the same tab.
      handleDynamicImportError(importError());
      jest.runOnlyPendingTimers();
      expect(reload).toHaveBeenCalledTimes(1);

      window.appConfig.version = "v2";
      handleDynamicImportError(importError());
      jest.runOnlyPendingTimers();
      expect(reload).toHaveBeenCalledTimes(2);
    });

    it.each([
      new Error(`Failed to fetch dynamically imported module: ${assetUrl}`),
      new TypeError("Failed to fetch"),
      new TypeError("Failed to fetch dynamically imported module: https://other.example/assets/Calendar.js"),
      new TypeError("Failed to fetch dynamically imported module: https://app.operately.com/other/Calendar.js"),
      new TypeError("Failed to fetch dynamically imported module: https://app.operately.com/assets/Calendar.css"),
    ])("ignores unrelated failures (%#)", (error) => {
      handleDynamicImportError(error);
      jest.runOnlyPendingTimers();
      expect(reload).not.toHaveBeenCalled();
    });

    it("leaves the fallback in place when offline or unversioned", () => {
      Object.defineProperty(window, "navigator", { configurable: true, value: { onLine: false } });
      handleDynamicImportError(importError());

      Object.defineProperty(window, "navigator", { configurable: true, value: { onLine: true } });
      window.appConfig.version = "";
      handleDynamicImportError(importError());

      jest.runOnlyPendingTimers();
      expect(reload).not.toHaveBeenCalled();
    });

    it.each(["getItem", "setItem"])("does not reload when session storage %s fails", (method) => {
      jest.spyOn(sessionStorage, method).mockImplementation(() => {
        throw new Error("storage blocked");
      });
      expect(() => handleDynamicImportError(importError())).not.toThrow();

      jest.runOnlyPendingTimers();
      expect(reload).not.toHaveBeenCalled();
    });
  });
});
