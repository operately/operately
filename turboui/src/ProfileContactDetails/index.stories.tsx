import type { Meta, StoryObj } from "@storybook/react-vite";
import React from "react";

import type { ProfileContactMethod } from "../ApiTypes";
import { ProfileContactDetails } from ".";

const meta = {
  title: "ProfileContactDetails",
  component: ProfileContactDetails,
} satisfies Meta<typeof ProfileContactDetails>;

export default meta;
type Story = StoryObj<typeof meta>;

const workEmail: ProfileContactMethod = {
  __typename: "contact_method",
  id: "work-email",
  type: "email",
  label: "Work email",
  value: "alex@example.com",
  preferred: true,
};

const mobile: ProfileContactMethod = {
  __typename: "contact_method",
  id: "mobile",
  type: "phone",
  label: "Personal mobile",
  value: "+1 202 555 0147",
  preferred: false,
  visibility: "selected_people",
  viewerIds: ["jordan"],
};

export const Viewer: Story = { args: { methods: [workEmail] } };

export const Owner: Story = {
  args: {
    methods: [{ ...workEmail, visibility: "company", viewerIds: [] }, mobile],
  },
  render: function OwnerStory(args) {
    const [methods, setMethods] = React.useState(args.methods);
    return (
      <ProfileContactDetails
        {...args}
        methods={methods}
        onSave={async (updates) => {
          setMethods(
            updates.map((entry) => ({
              ...entry,
              __typename: "contact_method",
              id: entry.id ?? crypto.randomUUID(),
              preferred: entry.preferred ?? false,
            })),
          );
          return true;
        }}
      />
    );
  },
};

export const EmptyOwner: Story = {
  ...Owner,
  args: { ...Owner.args, methods: [] },
};

export const Loading: Story = { args: { methods: [], loading: true } };
export const Failed: Story = { args: { methods: [], failed: true } };
