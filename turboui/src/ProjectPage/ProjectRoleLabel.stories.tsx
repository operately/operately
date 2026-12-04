import type { Meta, StoryObj } from "@storybook/react-vite";
import React from "react";
import { expect, userEvent, within } from "storybook/test";
import { FieldGroup, Form, useForm } from "../Forms";
import { ProjectRoleSelect } from "./ProjectRoleLabel";

const meta = {
  title: "Pages/Project/Role selectors",
  component: ProjectRoleSelect,
} satisfies Meta<typeof ProjectRoleSelect>;

export default meta;

export const ProjectCreation: StoryObj = {
  render: function ProjectCreationForm() {
    const form = useForm({ fields: { champion: "", reviewer: "" }, submit: async () => {} });
    const search = async () => [];
    return (
      <Form form={form}>
        <FieldGroup layout="grid">
          <ProjectRoleSelect role="champion" searchFn={search} />
          <ProjectRoleSelect role="reviewer" searchFn={search} required={false} />
        </FieldGroup>
      </Form>
    );
  },
  play: async ({ canvasElement }) => {
    const canvas = within(canvasElement);
    const page = within(canvasElement.ownerDocument.body);
    await expect(canvas.getByRole("combobox", { name: "Champion" })).toBeVisible();
    await expect(canvas.getByRole("combobox", { name: "Reviewer" })).toBeVisible();
    await expect(canvas.queryByText("This person leads the project and posts progress updates.")).toBeNull();

    await userEvent.hover(canvas.getByRole("img", { name: "Project champion" }));
    await expect(await page.findByRole("tooltip")).toHaveTextContent(
      "This person leads the project and posts progress updates.",
    );
    await userEvent.keyboard("{Escape}");
    canvas.getByRole("img", { name: "Project reviewer" }).focus();
    await expect(await page.findByRole("tooltip")).toHaveTextContent("acknowledging weekly check-ins");
  },
};
