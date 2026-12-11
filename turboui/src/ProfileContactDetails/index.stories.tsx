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

const github: ProfileContactMethod = {
  __typename: "contact_method",
  id: "github",
  type: "github",
  label: "",
  value: "Alex-Dev",
  preferred: false,
  visibility: "company",
};

const linkedin: ProfileContactMethod = {
  __typename: "contact_method",
  id: "linkedin",
  type: "linkedin",
  label: "",
  value: "https://www.linkedin.com/in/alex",
  preferred: false,
  visibility: "company",
};

const x: ProfileContactMethod = {
  __typename: "contact_method",
  id: "x",
  type: "x",
  label: "",
  value: "https://twitter.com/alex",
  preferred: false,
  visibility: "company",
};

export const Viewer: Story = { args: { methods: [workEmail, github, linkedin, x] } };

export const Owner: Story = {
  args: {
    methods: [{ ...workEmail, visibility: "company", viewerIds: [] }, mobile, github],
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
