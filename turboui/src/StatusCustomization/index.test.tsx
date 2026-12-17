import React from "react";
import { fireEvent, render, screen } from "@testing-library/react";
import "@testing-library/jest-dom";
import { StatusCustomizationModal } from ".";
import { StatusSelector } from "../StatusSelector";
import { AddStatusModal } from "../TaskBoard/KanbanView/AddStatusModal";

const waiting: StatusSelector.StatusOption = {
  id: "waiting",
  value: "waiting",
  label: "Waiting",
  color: "blue",
  icon: "circleDot",
  closed: false,
  index: 0,
};

function click(id: string) {
  const control = document.querySelector(`[data-test-id="${id}"]`);
  if (!control) throw new Error(`Missing control: ${id}`);
  fireEvent.click(control);
}

it("can display an open status in green without completing it", () => {
  const onSave = jest.fn();
  render(<StatusCustomizationModal isOpen statuses={[waiting]} onClose={jest.fn()} onSave={onSave} />);
  click("status-color-picker-0");
  click("status-display-color-green");
  click("save-statuses");
  expect(onSave).toHaveBeenCalledWith([expect.objectContaining({ ...waiting, displayColor: "green" })]);
});

it("keeps the Kanban workflow and stable value when resetting a custom color", () => {
  const status = { ...waiting, displayColor: "orange" as const };
  const onStatusUpdated = jest.fn();
  render(
    <AddStatusModal
      isOpen
      existingStatuses={[status]}
      statusToEdit={status}
      onClose={jest.fn()}
      onStatusCreated={jest.fn()}
      onStatusUpdated={onStatusUpdated}
    />,
  );
  click("status-appearance-trigger");
  expect(screen.getByRole("button", { name: "Orange" })).toHaveAttribute("aria-pressed", "true");
  click("status-display-color-default");
  click("status-save");
  expect(onStatusUpdated).toHaveBeenCalledWith({ ...waiting, displayColor: null });
});
