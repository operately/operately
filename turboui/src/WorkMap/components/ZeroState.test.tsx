import "@testing-library/jest-dom";
import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import React from "react";
import { MemoryRouter } from "react-router";

import { ZeroState } from "./ZeroState";
import { i18n, setupTestCatalog } from "../../../test/i18n";

setupTestCatalog();

const generalSpace = { id: "general", name: "General", link: "/spaces/general" };
const spaceSearch = jest.fn().mockResolvedValue([generalSpace]);
const templates = [{ id: "tpl-general", name: "General campaign", spaceId: "general" }];

function renderFirstProjectState(
  addItem = jest.fn().mockResolvedValue({ id: "project-1" }),
  onItemCreated = jest.fn(),
  options: {
    projectTemplates?: typeof templates;
    onCreateProjectTemplate?: (spaceId: string) => void;
  } = {},
) {
  render(
    <MemoryRouter>
      <ZeroState
        addingEnabled
        addItem={addItem}
        spaceSearch={spaceSearch}
        addItemDefaultSpace={generalSpace}
        variant="first-project"
        onItemCreated={onItemCreated}
        projectTemplates={options.projectTemplates ?? templates}
        onCreateProjectTemplate={options.onCreateProjectTemplate}
      />
    </MemoryRouter>,
  );

  return { addItem, onItemCreated };
}

describe("Work Map first-project state", () => {
  it("looks up the empty state, validation, and creation failure and can recover", async () => {
    i18n.addResourceBundle(
      "en",
      "translation",
      {
        "Add your first project": "Expanded translated heading for adding your very first project",
        "Project name": "Translated project name",
        "Enter a project name.": "Translated required name",
        "Must be at most {{maxLength}} characters long": "Translated limit: {{maxLength}} characters",
        "The project could not be created. Try again.": "Translated creation failure",
        "Create project": "Translated create project",
      },
      true,
      true,
    );
    const user = userEvent.setup();
    const addItem = jest.fn().mockRejectedValueOnce(new Error("offline")).mockResolvedValue({ id: "project-1" });
    const errorLog = jest.spyOn(console, "error").mockImplementation(() => {});
    try {
      const { onItemCreated } = renderFirstProjectState(addItem);
      expect(
        screen.getByRole("heading", { name: "Expanded translated heading for adding your very first project" }),
      ).toHaveClass("text-balance");
      await user.click(screen.getByRole("button", { name: "Translated create project" }));
      expect(await screen.findByRole("alert")).toHaveTextContent("Translated required name");
      fireEvent.change(screen.getByLabelText("Translated project name"), { target: { value: "x".repeat(256) } });
      await user.click(screen.getByRole("button", { name: "Translated create project" }));
      expect(await screen.findByRole("alert")).toHaveTextContent("Translated limit: 255 characters");
      expect(addItem).not.toHaveBeenCalled();
      fireEvent.change(screen.getByLabelText("Translated project name"), {
        target: { value: "User-authored project" },
      });
      await user.click(screen.getByRole("button", { name: "Translated create project" }));
      expect(await screen.findByRole("alert")).toHaveTextContent("Translated creation failure");
      await user.click(screen.getByRole("button", { name: "Translated create project" }));
      await waitFor(() => expect(onItemCreated).toHaveBeenCalledWith("project", "project-1"));
      expect(addItem).toHaveBeenLastCalledWith(expect.objectContaining({ name: "User-authored project" }));
    } finally {
      errorLog.mockRestore();
    }
  });

  it("focuses the hierarchy on creating a project", () => {
    renderFirstProjectState();

    expect(screen.getByRole("heading", { name: "Add your first project" })).toBeInTheDocument();
    expect(screen.getByLabelText("Project name")).toHaveAttribute("placeholder", "e.g. Launch the new website");
    expect(screen.getByRole("button", { name: "Create project" })).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Add a goal" })).toBeInTheDocument();
  });

  it("gives the project form the full onboarding column width", () => {
    renderFirstProjectState();

    const form = document.querySelector('[data-test-id="first-project-form"]');

    expect(form).toHaveClass("w-full");
    expect(form?.parentElement).toHaveClass("max-w-sm");
  });

  it("creates the project in General and reports the created item", async () => {
    const user = userEvent.setup();
    const { addItem, onItemCreated } = renderFirstProjectState();

    await user.type(screen.getByLabelText("Project name"), "Launch customer portal");
    await user.click(screen.getByRole("button", { name: "Create project" }));

    await waitFor(() => {
      expect(addItem).toHaveBeenCalledWith({
        name: "Launch customer portal",
        type: "project",
        space: generalSpace,
        parentId: null,
        accessLevels: { company: "edit", space: "edit" },
      });
      expect(onItemCreated).toHaveBeenCalledWith("project", "project-1");
    });
  });

  it("keeps the submission loading while navigation starts", async () => {
    const user = userEvent.setup();
    const { onItemCreated } = renderFirstProjectState();
    const submitButton = screen.getByRole("button", { name: "Create project" });

    await user.type(screen.getByLabelText("Project name"), "Launch customer portal");
    await user.click(submitButton);

    await waitFor(() => expect(onItemCreated).toHaveBeenCalled());
    expect(submitButton).toBeDisabled();
  });

  it("requires a project name", async () => {
    const user = userEvent.setup();
    const { addItem } = renderFirstProjectState();

    await user.click(screen.getByRole("button", { name: "Create project" }));

    expect(await screen.findByRole("alert")).toHaveTextContent("Enter a project name.");
    expect(addItem).not.toHaveBeenCalled();
  });

  it.each([
    { caseName: "a pasted 1,000-character name", name: "x".repeat(1000) },
    { caseName: "256 ASCII characters", name: "x".repeat(256) },
    { caseName: "256 combining-character code points", name: "e\u0301".repeat(128) },
  ])("rejects $caseName and preserves the input for correction", async ({ name }) => {
    const user = userEvent.setup();
    const { addItem, onItemCreated } = renderFirstProjectState();
    const nameInput = screen.getByLabelText("Project name");

    fireEvent.change(nameInput, { target: { value: name } });
    await user.click(screen.getByRole("button", { name: "Create project" }));

    expect(await screen.findByRole("alert")).toHaveTextContent("Must be at most 255 characters long");
    expect(nameInput).toHaveValue(name);
    expect(addItem).not.toHaveBeenCalled();
    expect(onItemCreated).not.toHaveBeenCalled();
  });

  it.each([
    { caseName: "255 ASCII characters", name: "x".repeat(255), submittedName: "x".repeat(255) },
    { caseName: "255 emoji", name: "😀".repeat(255), submittedName: "😀".repeat(255) },
    { caseName: "surrounding whitespace", name: `  ${"x".repeat(255)}  `, submittedName: "x".repeat(255) },
  ])("accepts $caseName", async ({ name, submittedName }) => {
    const user = userEvent.setup();
    const { addItem, onItemCreated } = renderFirstProjectState();

    fireEvent.change(screen.getByLabelText("Project name"), { target: { value: name } });
    await user.click(screen.getByRole("button", { name: "Create project" }));

    await waitFor(() => expect(onItemCreated).toHaveBeenCalledWith("project", "project-1"));
    expect(addItem).toHaveBeenCalledTimes(1);
    expect(addItem).toHaveBeenCalledWith(expect.objectContaining({ name: submittedName }));
    expect(screen.queryByRole("alert")).not.toBeInTheDocument();
  });

  it("creates the project once after an oversized name is corrected", async () => {
    const user = userEvent.setup();
    const { addItem, onItemCreated } = renderFirstProjectState();
    const nameInput = screen.getByLabelText("Project name");
    const createButton = screen.getByRole("button", { name: "Create project" });

    fireEvent.change(nameInput, { target: { value: "x".repeat(256) } });
    await user.click(createButton);
    expect(await screen.findByRole("alert")).toHaveTextContent("Must be at most 255 characters long");
    expect(addItem).not.toHaveBeenCalled();

    fireEvent.change(nameInput, { target: { value: "Launch customer portal" } });
    await user.click(createButton);

    await waitFor(() => expect(onItemCreated).toHaveBeenCalledWith("project", "project-1"));
    expect(addItem).toHaveBeenCalledTimes(1);
    expect(onItemCreated).toHaveBeenCalledTimes(1);
  });

  it("keeps goal creation available as the secondary path", async () => {
    const user = userEvent.setup();
    const { addItem, onItemCreated } = renderFirstProjectState();

    await user.click(screen.getByRole("button", { name: "Add a goal" }));

    expect(screen.getByRole("heading", { name: "Add goal" })).toBeInTheDocument();
    expect(screen.getByText("General")).toBeInTheDocument();

    await user.type(screen.getByPlaceholderText("e.g. Increase user acquisition"), "Improve customer retention");
    const submitButton = screen.getByRole("button", { name: "Add Goal" });
    await user.click(submitButton);

    await waitFor(() => {
      expect(addItem).toHaveBeenCalledWith({
        name: "Improve customer retention",
        type: "goal",
        space: generalSpace,
        parentId: null,
        accessLevels: { company: "edit", space: "edit" },
      });
      expect(onItemCreated).toHaveBeenCalledWith("goal", "project-1");
    });
    expect(submitButton).toBeDisabled();
  });

  it.each([
    { state: "no templates", projectTemplates: [] },
    { state: "available templates", projectTemplates: templates },
  ])("omits template controls with $state", ({ projectTemplates }) => {
    renderFirstProjectState(undefined, undefined, { projectTemplates, onCreateProjectTemplate: jest.fn() });

    expect(document.querySelector('[data-test-id="template"]')).not.toBeInTheDocument();
    expect(screen.queryByRole("combobox")).not.toBeInTheDocument();
    expect(screen.queryByLabelText("Project start date")).not.toBeInTheDocument();
  });
});
