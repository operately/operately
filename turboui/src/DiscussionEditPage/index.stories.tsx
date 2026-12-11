import React from "react";
import type { Meta, StoryObj } from "@storybook/react-vite";
import { DiscussionEditPage } from ".";
import type { DiscussionState } from "../ApiTypes";
import { defaultFormattedTimePreferences } from "../FormattedTime/types";
import { useScheduleFlowState } from "../SchedulePosting";
import { SubscribersSelector } from "../Subscriptions";
import { asSubscriber, genPeople } from "../utils/storybook/genPeople";
import { createMockRichEditorHandlers } from "../utils/storybook/richEditor";

const body = JSON.stringify({
  type: "doc",
  content: [{ type: "paragraph", content: [{ type: "text", text: "Can we confirm the launch date?" }] }],
});

const subscribers = genPeople(3).map((person) => asSubscriber(person, { isSubscribed: true }));

function EditDiscussionStory({ state, canPublish }: { state: DiscussionState; canPublish?: boolean }) {
  const initialScheduledAt = state === "scheduled" ? new Date(Date.now() + 86400000) : undefined;
  const scheduleFlow = useScheduleFlowState({ initialScheduledAt });
  const [subscriptionType, setSubscriptionType] = React.useState(SubscribersSelector.SubscriptionOption.ALL);
  const [selectedSubscribers, setSelectedSubscribers] = React.useState<SubscribersSelector.Subscriber[]>([]);

  return (
    <DiscussionEditPage
      pageTitle="Edit Discussion"
      navigation={[{ to: "/projects/launch", label: "Launch" }]}
      discussion={{ title: "Launch date", body, state }}
      canPublish={canPublish}
      discardDraft={
        state !== "published" && canPublish !== false
          ? { onDiscard: async () => {}, onSuccess: () => console.log("Discard draft") }
          : undefined
      }
      formattedTimePreferences={defaultFormattedTimePreferences}
      richTextHandlers={createMockRichEditorHandlers()}
      scheduleFlow={scheduleFlow}
      subscriptions={{
        mode: "edit",
        subscribers,
        selectedSubscribers,
        onSelectedSubscribersChange: setSelectedSubscribers,
        subscriptionType,
        onSubscriptionTypeChange: setSubscriptionType,
        alwaysNotify: [],
        allSubscribersLabel: "All subscribers",
      }}
      cancelPath="/discussions/launch-date"
      onSubmit={async (values) => console.log("Submit discussion", values)}
    />
  );
}

const meta = {
  title: "Pages/DiscussionEditPage",
  component: EditDiscussionStory,
  parameters: { layout: "fullscreen" },
} satisfies Meta<typeof EditDiscussionStory>;

export default meta;

type Story = StoryObj<typeof meta>;

export const Draft: Story = { args: { state: "draft" } };
export const DraftCollaborator: Story = { args: { state: "draft", canPublish: false } };
export const Scheduled: Story = { args: { state: "scheduled" } };
export const Published: Story = { args: { state: "published" } };
