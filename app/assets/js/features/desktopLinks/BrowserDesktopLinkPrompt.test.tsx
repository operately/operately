/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React from "react";
import { MemoryRouter } from "react-router";
import { act, renderHook } from "@/__tests__/renderHook";
import { navigateTo } from "@/utils/navigateTo";
import { useDesktopLinkPrompt } from "./index";

jest.mock("@/utils/navigateTo");

const preferenceKey = "prefer-operately-desktop-links";
const destination = "/example/tasks/task?tab=activity#comment";

function renderPrompt(path = destination) {
  const wrapper = ({ children }: React.PropsWithChildren) => (
    <MemoryRouter initialEntries={[path]}>{children}</MemoryRouter>
  );
  return renderHook(() => ({ prompt: useDesktopLinkPrompt() }), { initialProps: undefined, wrapper });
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

it("prompts on a fresh email link and keeps the same page in the browser when chosen", () => {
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
