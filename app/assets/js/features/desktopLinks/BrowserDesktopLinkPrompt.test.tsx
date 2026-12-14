/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React from "react";
import { MemoryRouter, useNavigate } from "react-router";
import { act, renderHook } from "@/__tests__/renderHook";
import { navigateTo } from "@/utils/navigateTo";
import { useBrowserDesktopLinks, useDesktopLinkPrompt } from "./index";

jest.mock("@/utils/navigateTo");

const preferenceKey = "prefer-operately-desktop-links";
const destination = "/example/tasks/task?tab=activity#comment";

function renderPrompt(path = destination) {
  const wrapper = ({ children }: React.PropsWithChildren) => (
    <MemoryRouter initialEntries={[path]}>{children}</MemoryRouter>
  );
  return renderHook(
    () => ({ prompt: useDesktopLinkPrompt(), desktopLinks: useBrowserDesktopLinks(), navigate: useNavigate() }),
    { initialProps: undefined, wrapper },
  );
}

function useExplicitDesktopAction() {
  const { result, unmount } = renderPrompt();
  act(() => result.current.desktopLinks?.onOpen());
  expect(navigateTo).toHaveBeenCalledTimes(1);
  expect(result.current.prompt).toBeUndefined();
  unmount();
  jest.mocked(navigateTo).mockClear();
}

beforeEach(() => {
  jest.clearAllMocks();
  window.localStorage.clear();
  Object.defineProperty(performance, "getEntriesByType", {
    configurable: true,
    value: jest.fn(() => [{ type: "navigate" }]),
  });
  jest.spyOn(document, "referrer", "get").mockReturnValue("https://mail.google.com/");
});

afterEach(() => jest.restoreAllMocks());

it("keeps external links in the browser when the user has never chosen to open in the desktop app", () => {
  expect(renderPrompt().result.current.prompt).toBeUndefined();
  expect(navigateTo).not.toHaveBeenCalled();
});

it("offers the preference on the next external entry after using the desktop action", () => {
  useExplicitDesktopAction();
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
  useExplicitDesktopAction();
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

it.each(["true", "false"])("preserves a stored choice of %s after an explicit open", (stored) => {
  window.localStorage.setItem(preferenceKey, stored);

  useExplicitDesktopAction();

  expect(window.localStorage.getItem(preferenceKey)).toBe(stored);
  expect(renderPrompt().result.current.prompt).toBeUndefined();
});

it("skips the prompt for navigation from another Operately page", () => {
  useExplicitDesktopAction();
  jest.spyOn(document, "referrer", "get").mockReturnValue(window.location.origin);
  expect(renderPrompt().result.current.prompt).toBeUndefined();
});

it("drops the prompt when navigating away from the external landing page", () => {
  useExplicitDesktopAction();
  const { result } = renderPrompt();
  expect(result.current.prompt).toBeDefined();

  act(() => result.current.navigate("/example/work-map"));
  expect(result.current.prompt).toBeUndefined();
});
