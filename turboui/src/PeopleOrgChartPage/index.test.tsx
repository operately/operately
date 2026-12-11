import React from "react";
import "@testing-library/jest-dom";
import { fireEvent, render, screen, within } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import { PeopleOrgChartPage } from ".";
import { i18n, setupTestCatalog } from "../../test/i18n";
import type { Person } from "../ApiTypes";

setupTestCatalog();
const person: Person = {
  __typename: "person",
  id: "manager",
  fullName: "Ana <resource> & Co",
  title: "Designer",
  email: "ana@example.com",
  avatarUrl: null,
  type: "member",
};
function chart(count: number): PeopleOrgChartPage.Chart {
  const root = { person, directReports: count, totalReports: count };
  return { root: [root], nodes: [root], expanded: [], toggle: jest.fn() };
}
function renderChart(value: PeopleOrgChartPage.Chart) {
  return render(
    <MemoryRouter>
      <PeopleOrgChartPage chart={value} profileHref={(id) => `/people/${id}`} idsMatch={(a, b) => !!a && a === b} />
    </MemoryRouter>,
  );
}

test.each([1, 2])("Portuguese report counts and actions use the catalog: %i", async (count) => {
  await i18n.changeLanguage("pt-BR");
  const value = chart(count);
  renderChart(value);
  expect(screen.getByRole("heading")).toHaveTextContent("Organograma");
  const button = screen.getByRole("button", {
    name: `Expandir ${count} ${count === 1 ? "subordinado" : "subordinados"} de ${person.fullName}`,
  });
  expect(screen.getByRole("link", { name: person.fullName })).toHaveAttribute("href", "/people/manager");
  fireEvent.click(button);
  expect(value.toggle).toHaveBeenCalledWith(person.id);
});

test.each([1, 2])("missing Portuguese plurals fall back to English: %i", async (count) => {
  i18n.removeResourceBundle("pt-BR", "translation");
  await i18n.changeLanguage("pt-BR");
  renderChart(chart(count));
  expect(
    screen.getByRole("button", {
      name: `Expand ${count} ${count === 1 ? "report" : "reports"} for ${person.fullName}`,
    }),
  ).toBeInTheDocument();
});

test("expanded charts use substituted labels and keep report links and callbacks", () => {
  i18n.addResourceBundle(
    "en",
    "translation",
    {
      "Org Chart": "Translated chart",
      "Collapse reports for {{name}}": "{{name}} — hide reports",
    },
    true,
    true,
  );
  const value = chart(1);
  value.expanded = [person.id];
  value.nodes.push({
    person: { ...person, id: "report", fullName: "Report name", manager: person },
    directReports: 0,
    totalReports: 0,
  });
  renderChart(value);
  expect(screen.getByRole("heading")).toHaveTextContent("Translated chart");
  const manager = screen.getByRole("link", { name: person.fullName });
  const report = screen.getByRole("link", { name: "Report name" });
  expect(report).toHaveAttribute("href", "/people/report");
  expect(manager.closest("li")).toContainElement(report);
  const toggle = screen.getByRole("button", { name: `${person.fullName} — hide reports` });
  expect(toggle).toHaveAttribute("aria-expanded", "true");
  fireEvent.click(toggle);
  expect(value.toggle).toHaveBeenCalledWith(person.id);
  expect(document.querySelector("resource")).toBeNull();
});

test("people without reports have no expand control", () => {
  renderChart(chart(0));
  expect(screen.getByRole("link", { name: person.fullName })).toBeInTheDocument();
  expect(screen.queryByRole("button")).not.toBeInTheDocument();
});

test("lists only people without connections when the chart notice is opened", () => {
  const value = chart(2);
  const independent = {
    person: { ...person, id: "independent", fullName: "Independent colleague" },
    directReports: 0,
    totalReports: 0,
  };
  const otherManager = { ...person, id: "other-manager", fullName: "Another manager" };
  const otherBranch = { person: otherManager, directReports: 1, totalReports: 1 };
  value.root.push(independent, otherBranch);
  value.nodes.push(independent, otherBranch, {
    person: { ...person, id: "other-report", fullName: "Another report", manager: otherManager },
    directReports: 0,
    totalReports: 0,
  });
  value.expanded = [otherManager.id];
  renderChart(value);

  const otherManagerLink = screen.getByRole("link", { name: otherManager.fullName });
  expect(screen.queryByText("Independent colleague")).not.toBeInTheDocument();
  expect(otherManagerLink.closest("li")).toContainElement(screen.getByRole("link", { name: "Another report" }));

  fireEvent.keyDown(screen.getByRole("button", { name: /^1 person is not shown/ }), { key: "Enter" });
  const menu = within(screen.getByRole("menu"));
  expect(menu.getByRole("menuitem", { name: "Independent colleague" })).toBeInTheDocument();
  expect(menu.queryByRole("menuitem", { name: otherManager.fullName })).not.toBeInTheDocument();
});
