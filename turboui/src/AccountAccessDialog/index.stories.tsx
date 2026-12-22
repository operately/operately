import type { Meta, StoryObj } from "@storybook/react-vite";
import { defaultFormattedTimePreferences } from "../FormattedTime";
import { AccountAccessDialog } from "./index";

const meta = {
  title: "Components/AccountAccessDialog",
  component: AccountAccessDialog,
  args: {
    account: { fullName: "Alex Martin", email: "alex@example.com" },
    canReview: true,
    formattedTimePreferences: defaultFormattedTimePreferences,
    onReview: async (input) => console.log(input),
    onClose: () => console.log("close"),
    onRetry: () => console.log("retry"),
    loadFailed: false,
    data: { version: 0, incidents: [] },
  },
} satisfies Meta<typeof AccountAccessDialog>;

export default meta;
type Story = StoryObj<typeof meta>;

export const Unrestricted: Story = {};
export const LoadFailed: Story = { args: { loadFailed: true } };

const openedAt = "2026-12-21T18:40:00Z";
const expiresAt = "2026-12-21T19:40:00Z";

export const Restricted: Story = {
  args: {
    data: {
      currentIncidentId: "recent",
      version: 3,
      incidents: [
        {
          id: "recent",
          status: "open",
          manual: false,
          openedAt,
          action: "restricted",
          expiresAt,
          events: [
            { id: "1", kind: "distinct_failures", action: "restricted", occurredAt: openedAt, count: 50, expiresAt },
          ],
        },
        {
          id: "prior",
          status: "confirmed",
          manual: false,
          openedAt: "2026-12-20T18:00:00Z",
          action: "none",
          events: [
            { id: "2", kind: "admin_denied", action: "none", occurredAt: "2026-12-20T18:00:00Z", count: 3 },
            {
              id: "3",
              kind: "confirm",
              action: "none",
              occurredAt: "2026-12-20T18:30:00Z",
              actorEmail: "admin@example.com",
              reason: "Verified against request logs",
            },
          ],
        },
      ],
    },
  },
};
