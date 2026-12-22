import type { Meta, StoryObj } from "@storybook/react-vite";
import { SaasAdminAccountActionsMenu } from "./index";

const meta = {
  title: "Components/SaasAdminAccountActionsMenu",
  component: SaasAdminAccountActionsMenu,
  parameters: { layout: "centered" },
  args: {
    account: { id: "account-123", siteAdmin: false },
    onAccess: () => console.log("Review restrictions"),
    onCopyId: () => console.log("Copy account ID"),
    onPromote: () => console.log("Promote account"),
    onDemote: () => console.log("Demote account"),
    onDelete: () => console.log("Delete account"),
  },
} satisfies Meta<typeof SaasAdminAccountActionsMenu>;

export default meta;
type Story = StoryObj<typeof meta>;

export const RegularAccount: Story = {};

export const RestrictedAccount: Story = {
  args: { account: { id: "restricted-123", siteAdmin: false, restriction: "suspended" } },
};

export const SiteAdmin: Story = {
  args: { account: { id: "admin-123", siteAdmin: true } },
};
