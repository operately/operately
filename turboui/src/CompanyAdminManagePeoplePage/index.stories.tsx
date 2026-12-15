import React from "react";
import type { Meta, StoryObj } from "@storybook/react-vite";
import { expect, userEvent, within } from "storybook/test";

import { CompanyAdminManagePeoplePage } from ".";
import { genPeople } from "../utils/storybook/genPeople";
import { AccessOptions } from "./types";

const meta = {
  title: "Pages/CompanyAdminManagePeoplePage",
  component: CompanyAdminManagePeoplePage,
  parameters: {
    layout: "fullscreen",
  },
} satisfies Meta<typeof CompanyAdminManagePeoplePage>;

export default meta;
type Story = StoryObj<typeof meta>;

const navigationItems = [
  { label: "Company Administration", to: "/admin" },
  { label: "Manage Team Members", to: "/admin/people" },
];

const inviteLink = "https://app.operately.com/join?token=demo-invite-token";

const examplePeople = genPeople(10);

const ACCESS_LEVEL_MAP: Record<AccessOptions, number> = {
  minimal_access: 1,
  view_access: 10,
  comment_access: 40,
  edit_access: 70,
};

function buildPerson(
  index: number,
  overrides: Partial<CompanyAdminManagePeoplePage.Person>,
): CompanyAdminManagePeoplePage.Person {
  const basePerson = examplePeople[index % examplePeople.length]!;
  return {
    id: basePerson.id,
    fullName: basePerson.fullName,
    title: basePerson.title,
    email: `${basePerson.id}@example.com`,
    avatarUrl: basePerson.avatarUrl,
    hasOpenInvitation: false,
    hasValidInvite: false,
    invitationExpired: false,
    expiresIn: null,
    profilePath: `/people/${basePerson.id}`,
    profileEditPath: `/people/${basePerson.id}/edit`,
    inviteLinkUrl: null,
    canRemove: true,
    accessLevel: 70, // EDIT_ACCESS
    ...overrides,
  };
}

const invitedPeople = [
  buildPerson(0, {
    hasOpenInvitation: true,
    hasValidInvite: true,
    expiresIn: "2 days",
    inviteLinkUrl: inviteLink,
  }),
];

const currentMembers = [
  buildPerson(1, {}),
  buildPerson(2, { accessLevel: 100 }), // FULL_ACCESS
  buildPerson(3, { accessLevel: 40 }), // COMMENT_ACCESS
  buildPerson(4, {}),
];

const outsideCollaborators = [
  buildPerson(5, { accessLevel: 10 }), // VIEW_ACCESS
  buildPerson(6, {}),
];

function StoryWrapper({ args }: { args: CompanyAdminManagePeoplePage.Props }) {
  const [people, setPeople] = React.useState({
    invited: args.invitedPeople,
    members: args.currentMembers,
    collaborators: args.outsideCollaborators || [],
  });

  const handleChangeAccessLevel = async (personId: string, accessLevel: AccessOptions) => {
    const numericAccessLevel = ACCESS_LEVEL_MAP[accessLevel];
    setPeople((prev) => ({
      ...prev,
      members: prev.members.map((p) => (p.id === personId ? { ...p, accessLevel: numericAccessLevel } : p)),
      collaborators: prev.collaborators.map((p) => (p.id === personId ? { ...p, accessLevel: numericAccessLevel } : p)),
    }));
    console.log(`Changed access level for person ${personId} to ${accessLevel}`);
  };

  return (
    <CompanyAdminManagePeoplePage
      {...args}
      currentMembers={people.members}
      outsideCollaborators={people.collaborators}
      onChangeAccessLevel={handleChangeAccessLevel}
    />
  );
}

const baseProps = {
  companyName: "Operately",
  navigationItems,
  addMemberPath: "/admin/people/new",
  invitedPeople,
  currentMembers,
  onRemovePerson: async () => {},
  onConvertToGuest: async () => {},
  onReissueInvitation: async () => inviteLink,
  onRenewInvitation: async () => inviteLink,
  onChangeAccessLevel: async (personId: string, accessLevel: AccessOptions) => {
    console.log(`Changed access level for person ${personId} to ${accessLevel}`);
  },
  permissions: {
    canEditTrustedEmailDomains: true,
    canInviteMembers: true,
    canRemoveMembers: true,
    canCreateSpace: true,
    canManageAdmins: true,
    isOwner: true,
    canEditMembersAccessLevels: true,
  },
};

export const Default: Story = {
  args: baseProps,
  render: (args) => <StoryWrapper args={args} />,
};

export const AdminViewingOwner: Story = {
  args: {
    ...baseProps,
    currentMembers: [buildPerson(2, { id: "owner", accessLevel: 100 })],
    permissions: { ...baseProps.permissions, canManageAdmins: false, isOwner: false },
  },
  play: async ({ canvasElement }: { canvasElement: HTMLElement }) => {
    const trigger = canvasElement.querySelector<HTMLElement>('[data-test-id="person-options-owner"]');
    if (!trigger) throw new Error("Missing owner menu");
    await userEvent.click(trigger);

    const menu = await within(canvasElement.ownerDocument.body).findByRole("menu");
    await expect(menu.querySelector('[data-test-id="view-profile"]')).toBeInTheDocument();
    await expect(menu.querySelector('[role="menuitem"][aria-haspopup="menu"]')).not.toBeInTheDocument();
    await expect(menu.querySelector('[data-test-id="convert-to-guest-owner"]')).not.toBeInTheDocument();
    await expect(menu.querySelector('[data-test-id="remove-person-owner"]')).not.toBeInTheDocument();
  },
};

export const WithOutsideCollaborators: Story = {
  args: {
    ...baseProps,
    outsideCollaborators,
  },
  render: (args) => <StoryWrapper args={args} />,
};
