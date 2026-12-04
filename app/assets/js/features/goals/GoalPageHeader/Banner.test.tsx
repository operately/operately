/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import { renderToStaticMarkup } from "react-dom/server";
import type { Goal } from "@/models/goals";
import { banner } from "./Banner";

jest.mock("../../../../../../turboui/node_modules/react", () => jest.requireActual("react"));

jest.mock("@/hooks/useFormattedTimePreferences", () => ({
  useFormattedTimePreferences: () => ({ locale: "en-US", timezone: "Etc/UTC", timeFormat: "12h" }),
}));

describe("goal status banner", () => {
  beforeAll(() => {
    jest.useFakeTimers();
    jest.setSystemTime(new Date("2025-01-01T12:00:00Z"));
  });

  afterAll(() => {
    jest.useRealTimers();
  });

  const goal = (overrides: Partial<Goal>): Goal => ({
    __typename: "goal",
    id: "goal-1",
    name: "Launch",
    status: "on_track",
    isClosed: false,
    closedAt: null,
    ...overrides,
  });

  function renderBanner(goal: Goal) {
    const container = document.createElement("div");
    container.innerHTML = renderToStaticMarkup(banner(goal));
    return container;
  }

  it("renders nothing for an active goal without status dates", () => {
    expect(renderToStaticMarkup(banner(goal({})))).toBe("");
  });

  it("renders the closing date for a closed goal", () => {
    const container = renderBanner(goal({ isClosed: true, closedAt: "2024-05-12T12:00:00Z" }));
    expect(container.querySelector('[data-test-id="goal-closed-banner"]')?.textContent).toContain("May 12th, 2024");
  });

  it.each([null, undefined])("renders nothing when the closing date is missing (%s)", (closedAt) => {
    expect(renderToStaticMarkup(banner(goal({ isClosed: true, closedAt })))).toBe("");
  });
});
