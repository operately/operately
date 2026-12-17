import "@testing-library/jest-dom";
import { act, fireEvent, render, renderHook, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import React from "react";

import { AddItemModal, useOptimisticCreation } from "./AddItemModal";
import { showErrorToast } from "../../Toasts";
import { i18n, setupTestCatalog } from "../../../test/i18n";

setupTestCatalog();

jest.mock("../../Toasts", () => ({ showErrorToast: jest.fn(() => "toast"), dismissToast: jest.fn() }));

jest.mock("react-select", () => {
  return function MockSelect({
    options,
    value,
    onChange,
  }: {
    options: { label: string; value: string }[];
    value?: { label: string; value: string };
    onChange: (option: { label: string; value: string } | null) => void;
  }) {
    return (
      <select
        aria-label="Template"
        value={value?.value ?? ""}
        onChange={(event) => onChange(options.find((option) => option.value === event.target.value) ?? null)}
      >
        {options.map((option) => (
          <option key={option.value} value={option.value}>
            {option.label}
          </option>
        ))}
      </select>
    );
  };
});

const generalSpace = { id: "general", name: "General", link: "/spaces/general" };
const otherSpace = { id: "other", name: "Other", link: "/spaces/other" };
const templates = [
  { id: "tpl-general", name: "General campaign", spaceId: "general" },
  { id: "tpl-other", name: "Other space template", spaceId: "other" },
];

describe("AddItemModal", () => {
  it.each(["goal", "project"] as const)("explains a denied %s creation and preserves the draft", async (type) => {
    const user = userEvent.setup();
    const close = jest.fn();
    const save = jest.fn().mockRejectedValue({ response: { status: 403 } });
    const consoleError = jest.spyOn(console, "error").mockImplementation(() => {});
    try {
      render(
        <AddItemModal
          isOpen
          close={close}
          parentGoal={null}
          spaceSearch={async () => [generalSpace]}
          save={save}
          space={generalSpace}
          initialItemType={type}
        />,
      );
      const name = screen.getByRole("textbox");
      await user.type(name, "Launch portal");
      const submit = screen.getByRole("button", { name: type === "goal" ? "Add Goal" : "Add Project" });
      await user.click(submit);

      await waitFor(() =>
        expect(showErrorToast).toHaveBeenCalledWith(
          type === "goal" ? "Failed to create the goal." : "Failed to create the project.",
          "You don't have permission to create goals or projects in this space. Choose another space or ask a space manager for Edit access.",
        ),
      );
      expect(name).toHaveValue("Launch portal");
      expect(screen.getByRole("button", { name: "General" })).toBeInTheDocument();
      expect(submit).toBeEnabled();
      expect(close).not.toHaveBeenCalled();
    } finally {
      consoleError.mockRestore();
    }
  });

  it("looks up the complete project action and its validation message", async () => {
    i18n.addResourceBundle(
      "en",
      "translation",
      { "Add Project": "Expanded add project action", "Cannot be empty": "Translated name validation" },
      true,
      true,
    );
    const save = jest.fn();
    render(
      <AddItemModal
        isOpen
        close={jest.fn()}
        parentGoal={null}
        spaceSearch={async () => []}
        save={save}
        space={generalSpace}
        initialItemType="project"
      />,
    );
    fireEvent.click(screen.getByRole("button", { name: "Expanded add project action" }));
    expect(await screen.findByText("Translated name validation")).toBeInTheDocument();
    expect(save).not.toHaveBeenCalled();
  });

  it("stops submitting when validation fails", async () => {
    const user = userEvent.setup();
    const save = jest.fn();

    render(
      <AddItemModal
        isOpen
        close={jest.fn()}
        parentGoal={null}
        spaceSearch={jest.fn().mockResolvedValue([generalSpace])}
        save={save}
        space={generalSpace}
      />,
    );

    const submitButton = screen.getByRole("button", { name: "Add Goal" });
    await user.click(submitButton);

    expect(await screen.findByText("Cannot be empty")).toBeInTheDocument();
    expect(submitButton).toBeEnabled();
    expect(save).not.toHaveBeenCalled();
  });

  it("hides templates when the type is goal", () => {
    render(
      <AddItemModal
        isOpen
        close={jest.fn()}
        parentGoal={null}
        spaceSearch={jest.fn().mockResolvedValue([generalSpace])}
        save={jest.fn()}
        space={generalSpace}
        templates={templates}
      />,
    );

    expect(screen.queryByLabelText("Template")).not.toBeInTheDocument();
  });

  it("shows space-filtered templates when the type is project", async () => {
    const user = userEvent.setup();

    render(
      <AddItemModal
        isOpen
        close={jest.fn()}
        parentGoal={null}
        spaceSearch={jest.fn().mockResolvedValue([generalSpace])}
        save={jest.fn()}
        space={generalSpace}
        templates={templates}
      />,
    );

    await user.click(screen.getByText("Project", { selector: "span.font-medium" }));

    expect(screen.getByLabelText("Template")).toBeInTheDocument();
    expect(screen.getByRole("option", { name: "General campaign" })).toBeInTheDocument();
    expect(screen.queryByRole("option", { name: "Other space template" })).not.toBeInTheDocument();
  });

  it("shows template creation last and uses the selected space", () => {
    const onCreateProjectTemplate = jest.fn();

    render(
      <AddItemModal
        isOpen
        close={jest.fn()}
        parentGoal={null}
        spaceSearch={jest.fn().mockResolvedValue([generalSpace])}
        save={jest.fn()}
        space={generalSpace}
        initialItemType="project"
        hideTypeSelector
        templates={templates}
        onCreateProjectTemplate={onCreateProjectTemplate}
      />,
    );

    const options = screen.getAllByRole("option");
    expect(options.at(-1)).toHaveTextContent("Create a project template");

    fireEvent.change(screen.getByLabelText("Template"), { target: { value: "create-project-template" } });

    expect(onCreateProjectTemplate).toHaveBeenCalledWith("general");
  });

  it("requires a start date when a template is selected", async () => {
    const user = userEvent.setup();
    const save = jest.fn();

    render(
      <AddItemModal
        isOpen
        close={jest.fn()}
        parentGoal={null}
        spaceSearch={jest.fn().mockResolvedValue([generalSpace])}
        save={save}
        space={generalSpace}
        initialItemType="project"
        hideTypeSelector
        templates={templates}
      />,
    );

    await user.type(screen.getByPlaceholderText("e.g. Implement new website design"), "Launch portal");
    fireEvent.change(screen.getByLabelText("Template"), { target: { value: "tpl-general" } });
    await user.click(screen.getByRole("button", { name: "Add Project" }));

    expect(await screen.findByRole("alert")).toHaveTextContent("Select a project start date.");
    expect(save).not.toHaveBeenCalled();
  });

  it("passes templateId and startDate when creating from a template", async () => {
    const user = userEvent.setup();
    const save = jest.fn().mockResolvedValue({ id: "project-1" });

    render(
      <AddItemModal
        isOpen
        close={jest.fn()}
        parentGoal={null}
        spaceSearch={jest.fn().mockResolvedValue([generalSpace])}
        save={save}
        space={generalSpace}
        initialItemType="project"
        hideTypeSelector
        templates={templates}
      />,
    );

    await user.type(screen.getByPlaceholderText("e.g. Implement new website design"), "Launch portal");
    fireEvent.change(screen.getByLabelText("Template"), { target: { value: "tpl-general" } });
    selectCurrentDate("Project start date");
    await user.click(screen.getByRole("button", { name: "Add Project" }));

    await waitFor(() => {
      expect(save).toHaveBeenCalledWith(
        expect.objectContaining({
          name: "Launch portal",
          type: "project",
          templateId: "tpl-general",
          startDate: expect.stringMatching(/^\d{4}-\d{2}-\d{2}$/),
        }),
      );
    });
  });

  it("retries the failed submission without touching the next draft", async () => {
    const user = userEvent.setup();
    const { result } = renderHook(useOptimisticCreation);
    const request = Promise.withResolvers<{ id: string }>();
    const save = jest.fn().mockReturnValueOnce(request.promise).mockResolvedValueOnce({ id: "goal" });
    const consoleError = jest.spyOn(console, "error").mockImplementation(() => {});
    try {
      render(
        <AddItemModal
          isOpen
          optimistic={result.current}
          close={jest.fn()}
          parentGoal={null}
          spaceSearch={async () => [generalSpace]}
          save={save}
          space={generalSpace}
        />,
      );

      const name = screen.getByRole("textbox");
      await user.click(screen.getByRole("switch"));
      await user.type(name, "Launch{Enter}");
      await waitFor(() => expect(name).toHaveValue(""));
      await user.type(name, "Next draft");
      request.reject(new Error("Cannot save"));
      await waitFor(() => expect(showErrorToast).toHaveBeenCalledWith(expect.any(String), "Launch", expect.anything()));
      const retry = jest.mocked(showErrorToast).mock.calls.at(-1)?.[2]?.action;
      expect(name).toHaveValue("Next draft");
      await act(async () => retry?.onClick());
      expect(save).toHaveBeenCalledTimes(2);
      expect(save.mock.calls[1]).toEqual(save.mock.calls[0]);
      expect(name).toHaveValue("Next draft");
    } finally {
      consoleError.mockRestore();
    }
  });

  it("clears and refocuses only the name when creating more projects", async () => {
    const user = userEvent.setup();
    const save = jest
      .fn()
      .mockResolvedValueOnce({ id: "project-1" })
      .mockResolvedValueOnce({ id: "project-2" });

    render(
      <AddItemModal
        isOpen
        close={jest.fn()}
        parentGoal={null}
        spaceSearch={jest.fn().mockResolvedValue([otherSpace])}
        save={save}
        space={generalSpace}
        initialItemType="project"
        hideTypeSelector
        templates={templates}
      />,
    );

    const nameInput = screen.getByPlaceholderText("e.g. Implement new website design");
    await user.type(nameInput, "First project");
    await user.click(screen.getByRole("button", { name: "General" }));
    await user.click(await screen.findByRole("button", { name: "Other" }));
    fireEvent.change(screen.getByLabelText("Template"), { target: { value: "tpl-other" } });
    selectCurrentDate("Project start date");
    await user.click(screen.getByRole("switch", { name: "Create more" }));
    await user.click(screen.getByRole("button", { name: "Add Project" }));

    await waitFor(() => expect(save).toHaveBeenCalledTimes(1));
    const firstProjectSettings = expect.objectContaining({
      name: "First project",
      space: otherSpace,
      templateId: "tpl-other",
      startDate: expect.stringMatching(/^\d{4}-\d{2}-\d{2}$/),
    });
    expect(save).toHaveBeenNthCalledWith(1, firstProjectSettings);
    expect(nameInput).toHaveValue("");
    await waitFor(() => expect(nameInput).toHaveFocus());

    await user.type(nameInput, "Second project");
    await user.click(screen.getByRole("button", { name: "Add Project" }));

    await waitFor(() => expect(save).toHaveBeenCalledTimes(2));
    expect(save).toHaveBeenNthCalledWith(
      2,
      expect.objectContaining({
        name: "Second project",
        space: otherSpace,
        templateId: "tpl-other",
        startDate: expect.stringMatching(/^\d{4}-\d{2}-\d{2}$/),
      }),
    );
  });
});

function selectCurrentDate(label: string) {
  const date = new Date();
  const isoDate = [
    date.getFullYear(),
    String(date.getMonth() + 1).padStart(2, "0"),
    String(date.getDate()).padStart(2, "0"),
  ].join("-");

  fireEvent.click(screen.getByLabelText(label));

  const day = document.querySelector(`[data-date="${isoDate}"]`);
  if (!day) throw new Error(`Could not find calendar day ${isoDate}`);

  fireEvent.click(day);
  fireEvent.click(screen.getByRole("button", { name: "Confirm" }));
}
