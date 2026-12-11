import React from "react";
import type { Meta, StoryObj } from "@storybook/react-vite";
import { PeoplePage } from ".";

const meta = { title: "Pages/PeoplePage", component: PeoplePage, parameters: { layout: "fullscreen" } } satisfies Meta<
  typeof PeoplePage
>;
export default meta;
type Story = StoryObj<typeof meta>;

const args: PeoplePage.Props = {
  title: "People",
  people: [
    {
      __typename: "person",
      id: "ana",
      fullName: "Ana Silva",
      title: "Designer",
      email: "ana@example.com",
      avatarUrl: null,
      type: "member",
    },
  ],
};
export const Default: Story = { args };
export const Empty: Story = { args: { ...args, people: [] } };

export const ExpandedText: Story = {
  args: { ...args, title: "All of the people in the company" },
  decorators: [
    (Story) => (
      <div className="relative min-h-screen" style={{ width: 375 }}>
        <Story />
      </div>
    ),
  ],
};
