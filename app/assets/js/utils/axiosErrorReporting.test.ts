import * as Sentry from "@sentry/react";
import axios, { AxiosError, AxiosHeaders, CanceledError } from "axios";

import { filterExpectedRequestErrors, installSentryAxiosInterceptor } from "./axiosErrorReporting";

jest.mock("@sentry/react", () => ({
  captureException: jest.fn(),
}));

function mockBrowser({ page = "/", online = true, visibilityState = "visible" } = {}) {
  Object.defineProperty(global, "window", {
    configurable: true,
    value: {
      appConfig: { sentry: { enabled: true } },
      location: new URL(page, "https://app.operately.com"),
      navigator: { onLine: online },
      document: { visibilityState },
    },
  });
}

function getResponseHandlers(client: any) {
  return client.interceptors.response.handlers.filter(Boolean);
}

function getRejectedHandler(client: any) {
  const handlers = getResponseHandlers(client);
  const latest = handlers[handlers.length - 1];

  if (!latest?.rejected) {
    throw new Error("Missing axios rejection handler");
  }

  return latest.rejected;
}

describe("installSentryAxiosInterceptor", () => {
  beforeEach(() => {
    jest.mocked(Sentry.captureException).mockReset();
    mockBrowser();
  });

  it("ignores explicit cancellations and preserves the rejection", async () => {
    const client = installSentryAxiosInterceptor(axios.create());
    const error = new CanceledError();

    await expect(getRejectedHandler(client)(error)).rejects.toBe(error);

    expect(Sentry.captureException).not.toHaveBeenCalled();
  });

  it("reports non-404 axios errors and preserves the rejection", async () => {
    const client = axios.create();
    installSentryAxiosInterceptor(client);

    const error = {
      isAxiosError: true,
      response: { status: 500 },
      config: { method: "post", url: "/api/v2/comments/create" },
    };

    await expect(getRejectedHandler(client)(error)).rejects.toBe(error);

    expect(Sentry.captureException).toHaveBeenCalledWith(
      error,
      expect.objectContaining({
        tags: expect.objectContaining({ source: "axios", handled: "true" }),
        extra: expect.objectContaining({
          method: "post",
          url: "/api/v2/comments/create",
          status: 500,
        }),
      }),
    );
  });

  it("ignores axios 404 errors", async () => {
    const client = axios.create();
    installSentryAxiosInterceptor(client);

    const error = {
      isAxiosError: true,
      response: { status: 404 },
      config: { method: "get", url: "/api/v2/projects/get" },
    };

    await expect(getRejectedHandler(client)(error)).rejects.toBe(error);

    expect(Sentry.captureException).not.toHaveBeenCalled();
  });

  it.each([401, 403, 410])("ignores axios %s errors", async (status) => {
    const client = axios.create();
    installSentryAxiosInterceptor(client);

    const error = {
      isAxiosError: true,
      response: { status },
      config: { method: "get", url: "/api/v2/projects/get" },
    };

    await expect(getRejectedHandler(client)(error)).rejects.toBe(error);

    expect(Sentry.captureException).not.toHaveBeenCalled();
  });

  it.each([
    [400, "invalid_invite_link_domains", false],
    [400, "unknown_validation_error", true],
    [500, "invalid_invite_link_domains", true],
  ])("reports status %s with validation code %s only when unexpected", async (status, code, report) => {
    const client = installSentryAxiosInterceptor(axios.create());
    const error = { isAxiosError: true, response: { status, data: { details: { code } } } };

    await expect(getRejectedHandler(client)(error)).rejects.toBe(error);
    expect(Sentry.captureException).toHaveBeenCalledTimes(report ? 1 : 0);
  });

  it.each([
    [503, "database_connection_queue_timeout", false],
    [503, "unknown_failure", true],
    [500, "database_connection_queue_timeout", true],
  ])("handles status %s and code %s without duplicating confirmed queue reports", async (status, code, report) => {
    const client = installSentryAxiosInterceptor(axios.create());
    const error = { isAxiosError: true, response: { status, data: { code } } };

    await expect(getRejectedHandler(client)(error)).rejects.toBe(error);
    expect(Sentry.captureException).toHaveBeenCalledTimes(report ? 1 : 0);
  });

  it.each([
    ["Network Error", AxiosError.ERR_NETWORK],
    ["Request aborted", AxiosError.ECONNABORTED],
  ])("reports %s (%s) without a response", async (message, code) => {
    const client = axios.create();
    installSentryAxiosInterceptor(client);

    const error = new AxiosError(message, code, {
      headers: new AxiosHeaders(),
      method: "get",
      url: "/api/v2/projects/get",
    });

    await expect(getRejectedHandler(client)(error)).rejects.toBe(error);

    expect(Sentry.captureException).toHaveBeenCalledWith(
      error,
      expect.objectContaining({
        extra: expect.objectContaining({
          method: "get",
          url: "/api/v2/projects/get",
          status: undefined,
          code,
        }),
      }),
    );
  });

  describe("theme request aborts", () => {
    const signInPage = "/log_in?redirect_to=%2Fworkspace%2Fprojects";
    const themeRequest = { headers: new AxiosHeaders(), method: "get", url: "/api/v2/get_theme", timeout: 0 };
    const event: Sentry.ErrorEvent = { type: undefined, event_id: "theme-request-error" };

    it("skips capture on the hidden sign-in page and preserves the rejection", async () => {
      mockBrowser({ page: signInPage, visibilityState: "hidden" });
      const client = installSentryAxiosInterceptor(axios.create());
      const error = new AxiosError("Request aborted", AxiosError.ECONNABORTED, themeRequest);

      await expect(getRejectedHandler(client)(error)).rejects.toBe(error);
      expect(Sentry.captureException).not.toHaveBeenCalled();
    });

    it("drops the Sentry event when the original exception is the hidden sign-in theme abort", () => {
      mockBrowser({ page: signInPage, visibilityState: "hidden" });
      const error = new AxiosError("Request aborted", AxiosError.ECONNABORTED, themeRequest);

      expect(filterExpectedRequestErrors(event, { originalException: error })).toBeNull();
    });

    it.each([
      { scenario: "the page is visible", browser: { visibilityState: "visible" } },
      { scenario: "the browser is offline", browser: { online: false } },
      { scenario: "the page is not sign-in", browser: { page: "/sign_up" } },
      { scenario: "the request is for a different endpoint", request: { url: "/api/v2/get_language" } },
      { scenario: "the request uses a different method", request: { method: "post" } },
      { scenario: "the request has a configured timeout", request: { timeout: 5000 } },
    ])("reports the abort when $scenario", async ({ browser, request }) => {
      mockBrowser({ page: signInPage, visibilityState: "hidden", ...browser });
      const client = installSentryAxiosInterceptor(axios.create());
      const error = new AxiosError("Request aborted", AxiosError.ECONNABORTED, { ...themeRequest, ...request });

      await expect(getRejectedHandler(client)(error)).rejects.toBe(error);
      expect(Sentry.captureException).toHaveBeenCalledWith(error, expect.anything());
      expect(filterExpectedRequestErrors(event, { originalException: error })).toBe(event);
    });

    it.each([AxiosError.ECONNABORTED, AxiosError.ETIMEDOUT])(
      "reports a configured timeout (%s) on hidden sign-in",
      async (code) => {
        mockBrowser({ page: signInPage, visibilityState: "hidden" });
        const client = installSentryAxiosInterceptor(axios.create());
        const error = new AxiosError("timeout of 5000ms exceeded", code, { ...themeRequest, timeout: 5000 });

        await expect(getRejectedHandler(client)(error)).rejects.toBe(error);
        expect(Sentry.captureException).toHaveBeenCalledWith(error, expect.anything());
        expect(filterExpectedRequestErrors(event, { originalException: error })).toBe(event);
      },
    );
  });

  it.each([
    { online: true, visibilityState: "visible", signalAborted: false },
    { online: false, visibilityState: "hidden", signalAborted: true },
  ])("includes diagnostic context: %j", async ({ online, visibilityState, signalAborted }) => {
    mockBrowser({ online, visibilityState });
    const controller = new AbortController();
    if (signalAborted) controller.abort();

    const client = installSentryAxiosInterceptor(axios.create());
    const error = new AxiosError("Network Error", AxiosError.ERR_NETWORK, {
      headers: new AxiosHeaders({ Authorization: "secret" }),
      data: { password: "secret" },
      method: "get",
      url: "/api/v2/get_language",
      timeout: 5000,
      signal: controller.signal,
    });

    await expect(getRejectedHandler(client)(error)).rejects.toBe(error);

    expect(Sentry.captureException).toHaveBeenCalledWith(
      error,
      expect.objectContaining({
        extra: {
          method: "get",
          url: "/api/v2/get_language",
          status: undefined,
          code: AxiosError.ERR_NETWORK,
          timeout: 5000,
          signalAborted,
          online,
          visibilityState,
        },
      }),
    );
  });

  it("installs only one interceptor per client", () => {
    const client = axios.create();

    installSentryAxiosInterceptor(client);
    installSentryAxiosInterceptor(client);

    expect(getResponseHandlers(client)).toHaveLength(1);
  });
});
