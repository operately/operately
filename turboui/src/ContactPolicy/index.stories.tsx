import React from "react";
import type { Meta, StoryObj } from "@storybook/react-vite";
import { fn } from "storybook/test";

import type { ProfileContactMethodType, ProfilePolicyRequirement } from "../ApiTypes";
import { ContactPolicyMemberList, ContactPolicyReminder, ContactPolicySettings } from ".";
import { ProfilePolicySettings } from "./ProfilePolicySettings";

const meta = { title: "Components/Contact policy" } satisfies Meta;
export default meta;
type Story = StoryObj<typeof meta>;

function SettingsPreview() {
  const [requiredTypes, setRequiredTypes] = React.useState<ProfileContactMethodType[]>(["phone", "email"]);

  return <ContactPolicySettings requiredTypes={requiredTypes} onSave={async (types) => setRequiredTypes(types)} />;
}

export const Settings: Story = { render: () => <SettingsPreview /> };

export const CompanyReminder: Story = {
  render: () => <ContactPolicyReminder missingTypes={["github"]} onUpdateContactDetails={fn()} />,
};

export const ProfileReminder: Story = {
  render: () => <ContactPolicyReminder missingTypes={["github"]} />,
};

export const MemberStatus: Story = {
  render: () => (
    <ContactPolicyMemberList
      members={[
        { id: "emily", fullName: "Emily Chen", avatarUrl: null, missingTypes: [] },
        { id: "noah", fullName: "Noah Williams", avatarUrl: null, missingTypes: ["email", "phone"] },
      ]}
    />
  ),
};

const profileMembers = [
  { id: "emily", fullName: "Emily Chen", avatarUrl: null, topLevel: true, missingRequirements: [] },
  {
    id: "noah",
    fullName: "Noah Williams",
    avatarUrl: null,
    topLevel: false,
    missingRequirements: ["manager", "profile_picture"],
  },
] satisfies React.ComponentProps<typeof ProfilePolicySettings>["members"];

export const ReportingLines: Story = {
  render: () => <ProfileRequirementPreview requirement="manager" />,
};

export const ProfilePicture: Story = {
  render: () => <ProfileRequirementPreview requirement="profile_picture" />,
};

function ProfileRequirementPreview({ requirement }: { requirement: ProfilePolicyRequirement }) {
  const [required, setRequired] = React.useState(true);
  return (
    <ProfilePolicySettings
      requirement={requirement}
      required={required}
      members={profileMembers}
      onSave={async (policy) => setRequired(policy.requireProfilePicture ?? policy.requireManager ?? required)}
    />
  );
}
