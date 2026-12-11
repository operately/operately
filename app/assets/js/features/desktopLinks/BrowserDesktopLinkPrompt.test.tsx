/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React from "react";
import { MemoryRouter } from "react-router";
import { act, renderHook } from "@/__tests__/renderHook";
import { useDesktopLinkPrompt } from "./index";

const preferenceKey = "prefer-operately-desktop-links";
const destination = "/example/tasks/task?tab=activity#comment";

function renderPrompt() {
  const wrapper = ({ children }: React.PropsWithChildren) => (
    <MemoryRouter initialEntries={[destination]}>{children}</MemoryRouter>
  );
  return renderHook(() => ({ prompt: useDesktopLinkPrompt() }), { initialProps: undefined, wrapper });
}

beforeEach(() => {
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

  unmount();
  expect(renderPrompt().result.current.prompt).toBeUndefined();
});

it.each(["true", "false"])("skips the prompt when the stored choice is %s", (stored) => {
  window.localStorage.setItem(preferenceKey, stored);
  expect(renderPrompt().result.current.prompt).toBeUndefined();
});

it("skips the prompt for navigation from another Operately page", () => {
  jest.spyOn(document, "referrer", "get").mockReturnValue(window.location.origin);
  expect(renderPrompt().result.current.prompt).toBeUndefined();
});
