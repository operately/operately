/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React, { act } from "react";
import { createRoot } from "react-dom/client";
import { MemoryRouter, useLocation } from "react-router";
import type { PeoplePage } from "turboui";
import i18n, { applyLanguage } from "@/i18n";
import { Page } from "./page";

jest.mock("./loader", () => ({
  useLoadedData: () => ({ company: { name: "Acme" }, people: [{ id: "person-1", fullName: "Alex Morgan" }] }),
}));
jest.mock("@/routes/paths", () => ({
  usePaths: () => ({
    base: "/people",
    peoplePath: () => "/people",
    profilePath(id: string) {
      return `${this.base}/${id}`;
    },
  }),
  compareIds: (a: string, b: string) => a === b,
}));
jest.mock("turboui", () => ({
  ...jest.requireActual("turboui"),
  PeoplePage: ({ title, people, preview }: PeoplePage.Props) => (
    <main data-title={title} data-person={preview?.person?.id}>
      <button onClick={() => preview?.onChange(people[0])}>Open preview</button>
      <button onClick={() => preview?.onChange(undefined)}>Close preview</button>
    </main>
  ),
}));

function RoutedPage({ url = "/people" }: { url?: string }) {
  return (
    <MemoryRouter initialEntries={[url]}>
      <Page />
      <CurrentSearch />
    </MemoryRouter>
  );
}

function CurrentSearch() {
  return <output>{useLocation().search}</output>;
}

afterEach(async () => {
  await applyLanguage("en");
});

test.each([
  ["en", "Acme People"],
  ["pt-BR", "Pessoas de Acme"],
  ["fr", "Annuaire · Acme"],
  ["es", "Personas de Acme"],
] as const)("page title follows the selected language: %s", async (language, title) => {
  await applyLanguage(language);
  (globalThis as { IS_REACT_ACT_ENVIRONMENT?: boolean }).IS_REACT_ACT_ENVIRONMENT = true;
  const container = document.createElement("div");
  const root = createRoot(container);
  try {
    act(() => root.render(<RoutedPage />));
    expect(container.querySelector("main")?.getAttribute("data-title")).toBe(title);
  } finally {
    act(() => root.unmount());
  }
});

test("page title looks up substituted wording", async () => {
  const original = i18n.getResource("en", "translation", "{{company}} People");
  i18n.addResource("en", "translation", "{{company}} People", "{{company}} directory");
  const container = document.createElement("div");
  const root = createRoot(container);
  try {
    act(() => root.render(<RoutedPage />));
    expect(container.querySelector("main")?.getAttribute("data-title")).toBe("Acme directory");
  } finally {
    act(() => root.unmount());
    i18n.addResource("en", "translation", "{{company}} People", original);
  }
});

test("restores the sidebar from the URL and updates the selected person without removing other parameters", () => {
  const container = document.createElement("div");
  const root = createRoot(container);
  try {
    act(() => root.render(<RoutedPage url="/people?other=value&person=person-1" />));
    expect(container.querySelector("main")?.dataset.person).toBe("person-1");

    const [open, close] = container.querySelectorAll("button");
    act(() => close.click());
    expect(container.querySelector("output")?.textContent).toBe("?other=value");
    expect(container.querySelector("main")?.dataset.person).toBeUndefined();

    act(() => open.click());
    expect(container.querySelector("output")?.textContent).toBe("?other=value&person=person-1");
  } finally {
    act(() => root.unmount());
  }
});
