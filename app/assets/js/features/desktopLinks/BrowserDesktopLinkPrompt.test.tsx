/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React from "react";
import { createMemoryRouter, RouterProvider, type RouteObject, useLocation } from "react-router";
import { act, renderHook, waitFor } from "@/__tests__/renderHook";
import { navigateTo } from "@/utils/navigateTo";
import { openDesktopOnEntry, useBrowserDesktopLinks, useDesktopLinkPrompt } from "./index";
import { DesktopLinkLandingPage, trackDesktopLinkLandingPage } from "./landingPage";

jest.mock("@/utils/navigateTo");

const preferenceKey = "prefer-operately-desktop-links";
const destination = "/example/tasks/task?tab=activity#comment";
const originalConfig = window.appConfig;
const TestContent = React.createContext<React.ReactNode>(null);

function TestPage() {
  return React.useContext(TestContent);
}

function renderPrompt(path = destination, extraRoutes: RouteObject[] = []) {
  const router = createMemoryRouter([...extraRoutes, { path: "*", Component: TestPage }], { initialEntries: [path] });
  const getLandingKey = trackDesktopLinkLandingPage(router);
  const wrapper = ({ children }: React.PropsWithChildren) => {
    React.useEffect(() => () => router.dispose(), []);
    return (
      <DesktopLinkLandingPage.Provider value={getLandingKey}>
        <TestContent.Provider value={children}>
          <RouterProvider router={router} />
        </TestContent.Provider>
      </DesktopLinkLandingPage.Provider>
    );
  };
  return {
    ...renderHook(
      () => ({ prompt: useDesktopLinkPrompt(), desktopLinks: useBrowserDesktopLinks(), location: useLocation() }),
      { initialProps: undefined, wrapper },
    ),
    router,
  };
}

beforeEach(() => {
  jest.clearAllMocks();
  window.localStorage.clear();
  window.appConfig = { ...originalConfig, desktopLinksEnabled: true };
  // jsdom lacks Request. These router tests only navigate with GET.
  Object.defineProperty(globalThis, "Request", {
    configurable: true,
    value: class {
      readonly method = "GET";
      constructor(
        public url: string,
        public options: { signal: AbortSignal },
      ) {}
      get signal() {
        return this.options.signal;
      }
    },
  });
  Object.defineProperty(performance, "getEntriesByType", {
    configurable: true,
    value: jest.fn(() => [{ type: "navigate" }]),
  });
  jest.spyOn(document, "referrer", "get").mockReturnValue("https://mail.google.com/");
});

afterEach(() => {
  window.appConfig = originalConfig;
  Reflect.deleteProperty(globalThis, "Request");
  jest.restoreAllMocks();
});

it("keeps browser links and controls off when the pilot is disabled, including a saved opt-in", () => {
  window.appConfig.desktopLinksEnabled = false;
  const { result, unmount } = renderPrompt();
  expect(result.current.prompt).toBeUndefined();
  expect(result.current.desktopLinks).toBeUndefined();
  unmount();

  window.localStorage.setItem(preferenceKey, "true");
  openDesktopOnEntry();
  expect(navigateTo).not.toHaveBeenCalled();
});

it("offers the preference on the first external entry and remembers the browser choice", () => {
  const { result, unmount } = renderPrompt();
  expect(result.current.prompt).toBeDefined();

  act(() => result.current.prompt?.onKeepBrowser());
  expect(window.localStorage.getItem(preferenceKey)).toBe("false");
  expect(result.current.prompt).toBeUndefined();
  expect(navigateTo).not.toHaveBeenCalled();

  unmount();
  expect(renderPrompt().result.current.prompt).toBeUndefined();
});

it("opens the exact notification in the desktop app and saves the choice", () => {
  const recipient = "test-recipient-token";
  const notification = destination.replace("#comment", "&desktop_recipient=" + recipient + "#comment");
  const { result } = renderPrompt(notification);

  act(() => result.current.prompt?.onOpenDesktop());

  const handoff = new URLSearchParams({ origin: window.location.origin, destination, recipient });
  expect(navigateTo).toHaveBeenCalledTimes(1);
  expect(navigateTo).toHaveBeenCalledWith("operately://open?" + handoff.toString());
  expect(window.localStorage.getItem(preferenceKey)).toBe("true");
  expect(result.current.prompt).toBeUndefined();
});

it.each(["true", "false"])("skips the prompt when the stored choice is %s", (stored) => {
  window.localStorage.setItem(preferenceKey, stored);
  expect(renderPrompt().result.current.prompt).toBeUndefined();
});

it("skips the prompt for navigation from another Operately page", () => {
  jest.spyOn(document, "referrer", "get").mockReturnValue(window.location.origin);
  expect(renderPrompt().result.current.prompt).toBeUndefined();
});

it("drops the prompt when navigating away from the external landing page", async () => {
  const { result, router } = renderPrompt();
  expect(result.current.prompt).toBeDefined();

  await act(() => router.navigate("/example/work-map"));
  expect(result.current.prompt).toBeUndefined();
});

it("offers the prompt after the initial lobby redirect and hides it after internal navigation", async () => {
  const { result, router } = renderPrompt("/", [
    {
      path: "/",
      loader: () => ({ status: 302, statusText: "Found", headers: new Headers({ Location: "/example" }), body: null }),
      Component: TestPage,
      HydrateFallback: () => null,
    },
  ]);

  await waitFor(() => expect(result.current.location.pathname).toBe("/example"));
  expect(result.current.prompt).toBeDefined();

  await act(() => router.navigate("/example/work-map"));
  expect(result.current.prompt).toBeUndefined();
});
