import React from "react";
import type { Meta, StoryObj } from "@storybook/react-vite";
import { expect, within } from "storybook/test";
import { KpiReadingSource } from "./KpiReadingSource";

const meta = {
  title: "Components/GoalTargetList/KpiReadingSource",
  component: KpiReadingSource,
} satisfies Meta<typeof KpiReadingSource>;

export default meta;
type Story = StoryObj<typeof meta>;

const source = { name: "Weekly active teams", href: "/spaces/product/kpis/weekly-active-teams" };

export const WithSource: Story = {
  args: { source },
  play: async ({ canvasElement }) => {
    const link = within(canvasElement).getByRole("link", { name: source.name });
    await expect(link).toHaveAttribute("href", source.href);
    await expect(link).toHaveAttribute("target", "_blank");
  },
};

export const WithoutSource: Story = {
  args: {},
  play: async ({ canvasElement }) => {
    await expect(within(canvasElement).queryByRole("link")).not.toBeInTheDocument();
  },
};

export const LongName: Story = {
  args: {
    source: { ...source, name: "Weekly active teams that completed their first customer onboarding project" },
  },
  decorators: [
    (Story) => (
      <div className="w-56 max-w-full">
        <Story />
      </div>
    ),
  ],
};
