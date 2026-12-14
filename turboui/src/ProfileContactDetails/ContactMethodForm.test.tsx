import React from "react";
import "@testing-library/jest-dom";
import { fireEvent, render, screen, waitFor } from "@testing-library/react";

import { setupTestCatalog } from "../../test/i18n";
import { ContactMethodForm } from "./ContactMethodForm";

setupTestCatalog();

function renderGitHubForm() {
  const onSave = jest.fn();
  render(
    <ContactMethodForm
      initial={{ id: "work", type: "github", label: "Work", value: "Alex" }}
      onClose={jest.fn()}
      onSave={onSave}
    />,
  );

  const input = screen.getByDisplayValue("Alex");
  const submit = (value: string) => {
    fireEvent.change(input, { target: { value } });
    fireEvent.click(screen.getByRole("button", { name: "Save" }));
  };

  return { input, submit, onSave };
}

test("shows an inline error for a GitHub profile link and lets the user correct it", async () => {
  const { input, submit, onSave } = renderGitHubForm();
  const link = "https://github.com/Alex-Dev";
  submit(link);

  expect(input).toHaveValue(link);
  expect(input).toHaveAttribute("aria-invalid", "true");
  expect(input).toHaveAttribute("aria-describedby", screen.getByRole("alert").id);
  expect(onSave).not.toHaveBeenCalled();

  submit("Alex-Dev");
  await waitFor(() => expect(onSave).toHaveBeenCalledWith(expect.objectContaining({ value: "Alex-Dev" })));
  expect(input).not.toHaveAttribute("aria-invalid");
});

test("clears GitHub feedback when switching to another contact type", () => {
  const { input, submit } = renderGitHubForm();
  submit("alex@example.com");
  expect(input).toHaveAttribute("aria-invalid", "true");

  fireEvent.keyDown(screen.getByRole("combobox"), { key: "ArrowDown" });
  fireEvent.click(screen.getByRole("option", { name: "Email" }));
  expect(input).not.toHaveAttribute("aria-invalid");
});
