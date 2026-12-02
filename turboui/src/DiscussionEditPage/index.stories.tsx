import React from "react";
import type { Meta, StoryObj } from "@storybook/react-vite";
import { DiscussionEditPage } from ".";
import type { DiscussionState } from "../ApiTypes";
import { defaultFormattedTimePreferences } from "../FormattedTime/types";
import { useScheduleFlowState } from "../SchedulePosting";
import { createMockRichEditorHandlers } from "../utils/storybook/richEditor";

const body = JSON.stringify({
  type: "doc",
  content: [{ type: "paragraph", content: [{ type: "text", text: "Can we confirm the launch date?" }] }],
});

function EditDiscussionStory({ state }: { state: DiscussionState }) {
  const initialScheduledAt = state === "scheduled" ? new Date(Date.now() + 86400000) : undefined;
  const scheduleFlow = useScheduleFlowState({ initialScheduledAt });
  return (
    <DiscussionEditPage
      pageTitle="Edit Discussion"
      navigation={[{ to: "/projects/launch", label: "Launch" }]}
      discussion={{ title: "Launch date", body, state }}
      formattedTimePreferences={defaultFormattedTimePreferences}
      richTextHandlers={createMockRichEditorHandlers()}
      scheduleFlow={scheduleFlow}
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
export const Scheduled: Story = { args: { state: "scheduled" } };
export const Published: Story = { args: { state: "published" } };
