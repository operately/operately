/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React from "react";
import { MemoryRouter, useNavigate } from "react-router";
import { act, renderHook } from "@/__tests__/renderHook";
import { navigateTo } from "@/utils/navigateTo";
import { openDesktopOnEntry, useBrowserDesktopLinks, useDesktopLinkPrompt } from "./index";

jest.mock("@/utils/navigateTo");

const preferenceKey = "prefer-operately-desktop-links";
const destination = "/example/tasks/task?tab=activity#comment";
const originalConfig = window.appConfig;

function renderPrompt(path = destination) {
  const wrapper = ({ children }: React.PropsWithChildren) => (
    <MemoryRouter initialEntries={[path]}>{children}</MemoryRouter>
  );
  return renderHook(
    () => ({ prompt: useDesktopLinkPrompt(), desktopLinks: useBrowserDesktopLinks(), navigate: useNavigate() }),
    { initialProps: undefined, wrapper },
  );
}

beforeEach(() => {
  jest.clearAllMocks();
  window.localStorage.clear();
  window.appConfig = { ...originalConfig, desktopLinksEnabled: true };
  Object.defineProperty(performance, "getEntriesByType", {
    configurable: true,
    value: jest.fn(() => [{ type: "navigate" }]),
  });
  jest.spyOn(document, "referrer", "get").mockReturnValue("https://mail.google.com/");
});

afterEach(() => {
  window.appConfig = originalConfig;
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

it("drops the prompt when navigating away from the external landing page", () => {
  const { result } = renderPrompt();
  expect(result.current.prompt).toBeDefined();

  act(() => result.current.navigate("/example/work-map"));
  expect(result.current.prompt).toBeUndefined();
});
