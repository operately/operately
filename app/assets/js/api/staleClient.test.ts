import {
  handleDynamicImportError,
  handleStaleClientError,
  recordDynamicImportError,
  resetStaleClientReloadForTest,
} from "./staleClient";
import { showErrorToast } from "turboui";
import i18n, { applyLanguage } from "@/i18n";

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
  const fetch = jest.fn<ReturnType<typeof window.fetch>, Parameters<typeof window.fetch>>();

  beforeEach(() => {
    jest.useFakeTimers();

    Object.defineProperty(global, "window", {
      configurable: true,
      value: {
        appConfig: { version: "v1" },
        fetch,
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
    fetch.mockReset();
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
    function reportPreloadError(error: Error) {
      recordDynamicImportError(Object.assign(new Event("vite:preloadError", { cancelable: true }), { payload: error }));
      return handleDynamicImportError(error);
    }

    function versionResponse(version?: string, status = 200) {
      return new Response(null, { status, headers: version ? { "x-operately-version": version } : {} });
    }

    it("recovers when a newer release no longer serves the selected language catalog", async () => {
      const error = new TypeError("Missing language chunk");
      recordDynamicImportError(Object.assign(new Event("vite:preloadError"), { payload: error }));
      fetch.mockResolvedValue(versionResponse("v2"));
      jest.doMock("../generated/locales/de.json", () => {
        throw error;
      });
      try {
        await applyLanguage("de");
        expect(i18n.language).toBe("en");
        await jest.runOnlyPendingTimersAsync();
        expect(reload).toHaveBeenCalledTimes(1);
      } finally {
        jest.dontMock("../generated/locales/de.json");
      }
    });

    it("reloads the current address once after a Vite import failure on an older release", async () => {
      fetch.mockResolvedValue(versionResponse("v2"));
      const address = window.location.href;
      const error = new TypeError("'text/html' is not a valid JavaScript MIME type for module script");
      await Promise.all([reportPreloadError(error), reportPreloadError(error)]);
      jest.runOnlyPendingTimers();

      expect(fetch).toHaveBeenCalledTimes(1);
      expect(fetch).toHaveBeenCalledWith("/health", { method: "HEAD", cache: "no-store" });
      expect(reload).toHaveBeenCalledTimes(1);
      expect(window.location.href).toBe(address);

      resetStaleClientReloadForTest(); // Simulate the next application initialization in the same tab.
      await reportPreloadError(error);
      jest.runOnlyPendingTimers();
      expect(reload).toHaveBeenCalledTimes(1);
    });

    it.each([
      ["the current release", "v1", 200],
      ["no release header", undefined, 200],
      ["an unhealthy server", "v2", 503],
    ])("keeps the error page when the version check returns %s", async (_, version, status) => {
      fetch.mockResolvedValue(versionResponse(version, status));
      await reportPreloadError(new TypeError("Importing a module script failed."));
      jest.runOnlyPendingTimers();
      expect(reload).not.toHaveBeenCalled();
    });

    it("does not check the release for errors Vite did not report", async () => {
      await handleDynamicImportError(new TypeError("Failed to fetch dynamically imported module: /assets/chunk.js"));
      expect(fetch).not.toHaveBeenCalled();
    });

    it("leaves the fallback in place when offline or unversioned", async () => {
      Object.defineProperty(window, "navigator", { configurable: true, value: { onLine: false } });
      await reportPreloadError(new TypeError("Importing a module script failed."));

      Object.defineProperty(window, "navigator", { configurable: true, value: { onLine: true } });
      window.appConfig.version = "";
      await reportPreloadError(new TypeError("Importing a module script failed."));

      expect(fetch).not.toHaveBeenCalled();
    });

    it("keeps the error page when the version request fails", async () => {
      fetch.mockRejectedValue(new TypeError("Failed to fetch"));
      await reportPreloadError(new TypeError("Importing a module script failed."));
      jest.runOnlyPendingTimers();
      expect(reload).not.toHaveBeenCalled();
    });

    it.each(["getItem", "setItem"])("does not reload when session storage %s fails", async (method) => {
      fetch.mockResolvedValue(versionResponse("v2"));
      jest.spyOn(sessionStorage, method).mockImplementation(() => {
        throw new Error("storage blocked");
      });
      await reportPreloadError(new TypeError("Importing a module script failed."));

      jest.runOnlyPendingTimers();
      expect(reload).not.toHaveBeenCalled();
    });
  });
});
