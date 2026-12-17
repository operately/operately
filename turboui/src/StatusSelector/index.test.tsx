import React from "react";
import { fireEvent, render, screen } from "@testing-library/react";
import "@testing-library/jest-dom";

import { StatusSelector } from "./index";

const statuses = [
  { id: "in_progress", value: "in_progress", label: "In progress", icon: "circleDot", color: "blue", index: 0 },
] as const satisfies ReadonlyArray<StatusSelector.StatusOption>;

describe("StatusSelector", () => {
  it("shows the chosen color and names the icon-only list control", () => {
    const status = { ...statuses[0], label: "Waiting", displayColor: "orange" as const };
    render(<StatusSelector statusOptions={[status]} status={status} onChange={jest.fn()} />);
    const trigger = screen.getByRole("button", { name: status.label });
    expect(trigger.querySelector("svg")).toHaveClass("text-orange-600");
  });

  it("keeps the default trigger as a compact control", () => {
    render(
      <StatusSelector
        statusOptions={statuses}
        status={statuses[0]}
        onChange={jest.fn()}
        showFullBadge
        testId="status-selector"
      />,
    );

    const trigger = document.querySelector('[data-test-id="status-selector"]');
    expect(trigger).not.toHaveClass("border-surface-outline");
    expect(trigger).not.toHaveClass("w-full");
  });

  it("uses a form-field trigger that fills the bordered box", () => {
    render(
      <StatusSelector
        variant="form-field"
        statusOptions={statuses}
        status={statuses[0]}
        onChange={jest.fn()}
        testId="status-selector"
      />,
    );

    const trigger = document.querySelector('[data-test-id="status-selector"]');
    expect(trigger).toHaveClass("border-surface-outline");
    expect(trigger).toHaveClass("w-full");
    expect(trigger).toHaveTextContent("In progress");
  });

  it("uses a consistent focus ring and matches the form-field width", async () => {
    render(
      <StatusSelector
        variant="form-field"
        statusOptions={statuses}
        status={statuses[0]}
        onChange={jest.fn()}
        testId="status-selector"
      />,
    );

    const trigger = document.querySelector('[data-test-id="status-selector"]');
    expect(trigger).toHaveClass("focus:ring-brand-1");

    fireEvent.click(trigger!);

    const searchInput = await screen.findByPlaceholderText("Change status...");
    expect(searchInput).toHaveClass("focus:outline-none", "focus:ring-2", "focus:ring-brand-1");
    expect(searchInput.closest("[data-side]")).toHaveClass("w-[var(--radix-popover-trigger-width)]");
  });

  it("keeps hook order when status options appear or disappear", () => {
    const { rerender } = render(
      <StatusSelector statusOptions={[]} status={null} onChange={jest.fn()} testId="status-selector" />,
    );

    expect(document.querySelector('[data-test-id="status-selector"]')).toBeNull();

    rerender(
      <StatusSelector statusOptions={statuses} status={statuses[0]} onChange={jest.fn()} testId="status-selector" />,
    );

    expect(document.querySelector('[data-test-id="status-selector"]')).not.toBeNull();

    rerender(<StatusSelector statusOptions={[]} status={null} onChange={jest.fn()} testId="status-selector" />);

    expect(document.querySelector('[data-test-id="status-selector"]')).toBeNull();
  });

  it("closes a controlled selector when status options become empty", () => {
    const onOpenChange = jest.fn();
    const { rerender } = render(
      <StatusSelector
        statusOptions={statuses}
        status={statuses[0]}
        onChange={jest.fn()}
        isOpen
        onOpenChange={onOpenChange}
        testId="status-selector"
      />,
    );

    expect(screen.getByPlaceholderText("Change status...")).toBeInTheDocument();

    rerender(
      <StatusSelector
        statusOptions={[]}
        status={null}
        onChange={jest.fn()}
        isOpen
        onOpenChange={onOpenChange}
        testId="status-selector"
      />,
    );

    expect(onOpenChange).toHaveBeenCalledWith(false);

    rerender(
      <StatusSelector
        statusOptions={statuses}
        status={statuses[0]}
        onChange={jest.fn()}
        isOpen={false}
        onOpenChange={onOpenChange}
        testId="status-selector"
      />,
    );

    expect(screen.queryByPlaceholderText("Change status...")).not.toBeInTheDocument();
  });

  it("stays closed after status options return", async () => {
    const { rerender } = render(
      <StatusSelector statusOptions={statuses} status={statuses[0]} onChange={jest.fn()} testId="status-selector" />,
    );

    fireEvent.click(document.querySelector('[data-test-id="status-selector"]')!);
    expect(await screen.findByPlaceholderText("Change status...")).toBeInTheDocument();

    rerender(<StatusSelector statusOptions={[]} status={null} onChange={jest.fn()} testId="status-selector" />);
    rerender(
      <StatusSelector statusOptions={statuses} status={statuses[0]} onChange={jest.fn()} testId="status-selector" />,
    );

    expect(screen.queryByPlaceholderText("Change status...")).not.toBeInTheDocument();
  });
});
