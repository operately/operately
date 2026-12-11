import React from "react";
import "@testing-library/jest-dom";
import { fireEvent, render, screen, within } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import { PeoplePage } from ".";
import { setupTestCatalog } from "../../test/i18n";
import type { Person } from "../ApiTypes";

setupTestCatalog();
const person: Person = {
  __typename: "person",
  id: "person",
  fullName: "Ana <resource> & Co",
  title: "Designer",
  email: "ana@example.com",
  avatarUrl: null,
  type: "member",
};

function renderPeople(people = [person]) {
  return render(
    <MemoryRouter>
      <PeoplePage title="People <strong> & Co" people={people} />
    </MemoryRouter>,
  );
}

test("renders literal names in the directory and preview", () => {
  renderPeople();
  expect(screen.getByRole("heading")).toHaveTextContent("People <strong> & Co");
  expect(screen.getByText(person.title)).toBeVisible();
  expect(document.querySelector("strong, resource")).toBeNull();

  fireEvent.click(screen.getByRole("button", { name: person.fullName }));
  const preview = screen.getByRole("dialog", { name: person.fullName });
  expect(within(preview).getByRole("heading", { name: person.fullName })).toBeInTheDocument();
  expect(within(preview).queryByRole("link")).not.toBeInTheDocument();
});

test("renders the page title when the directory is empty", () => {
  renderPeople([]);
  expect(screen.getByRole("heading")).toHaveTextContent("People <strong> & Co");
  expect(screen.queryByRole("button")).not.toBeInTheDocument();
});
