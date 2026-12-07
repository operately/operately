/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import * as Sentry from "@sentry/react";
import { AxiosError, AxiosHeaders } from "axios";

jest.mock("@sentry/react", () => ({
  init: jest.fn(),
  reactRouterV7BrowserTracingIntegration: jest.fn(() => ({})),
  wrapCreateBrowserRouterV7: jest.fn((createRouter) => createRouter),
}));
jest.mock("./routes", () => ({ createAppRoutes: jest.fn(() => ({})) }));
jest.mock("@/signals", () => ({ init: jest.fn() }));
jest.mock("@/analytics", () => ({ startAnalytics: jest.fn() }));
jest.mock("@/api/socket", () => ({}));
jest.mock("./i18n", () => ({}));
jest.mock("turboui", () => ({ ToasterBar: () => null }));
jest.mock("@/contexts/ThemeContext", () => ({ ThemeProvider: ({ children }) => children }));
jest.mock("@/utils/sentryContext", () => ({ configureSentryUser: jest.fn() }));

it("registers the expected request filter for automatic browser capture", () => {
  window.appConfig = { ...window.appConfig, sentry: { enabled: true, dsn: "test-dsn" } };
  const consoleError = jest.spyOn(console, "error").mockImplementation(() => undefined);

  try {
    require("./app");

    const beforeSend = jest.mocked(Sentry.init).mock.calls[0]?.[0].beforeSend;
    expect(beforeSend).toEqual(expect.any(Function));

    const event = { type: undefined, event_id: "automatic-browser-event" };
    const config = { headers: new AxiosHeaders() };
    const error = new AxiosError("Request failed", undefined, config, undefined, {
      data: {},
      status: 404,
      statusText: "",
      headers: new AxiosHeaders(),
      config,
    });
    expect(beforeSend?.(event, { originalException: error })).toBeNull();
    expect(beforeSend?.(event, { originalException: new Error("Unexpected failure") })).toBe(event);
  } finally {
    consoleError.mockRestore();
  }
});
