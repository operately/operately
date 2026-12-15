import React from "react";
import { assertPresent } from "../utils/assertions";
import { genPeople } from "../utils/storybook/genPeople";
import { exampleConversation, useStoryComments } from "../utils/storybook/useStoryComments";
import type { Meta, StoryObj } from "@storybook/react-vite";
import { fn } from "storybook/test";
import { DiscussionPage } from ".";
import { defaultFormattedTimePreferences } from "../FormattedTime";
import { asRichText } from "../utils/storybook/richContent";
import { createMockRichTextHandlers } from "../utils/storybook/richEditor";

const meta = {
  title: "Pages/DiscussionPage",
  component: DiscussionPage,
  args: {
    pageTitle: "Launch date",
    testId: "discussion-page",
    navigation: [{ to: "/goals/launch", label: "Launch" }],
    discussion: {
      title: "Launch date",
      body: asRichText("Can we confirm the launch date?"),
      author: null,
      insertedAt: new Date("2026-09-01T14:00:00Z"),
    },
    editLink: "/discussions/launch-date/edit",
    editOption: { testId: "edit", keepOutsideOnBigScreen: true },
    formattedTimePreferences: defaultFormattedTimePreferences,
    richTextHandlers: createMockRichTextHandlers(),
  },
} satisfies Meta<typeof DiscussionPage>;

export default meta;

type Story = StoryObj<typeof meta>;

const [currentUser, author] = genPeople(2);
assertPresent(currentUser);
assertPresent(author);
const conversation = exampleConversation(
  currentUser,
  author,
  "Is support available on Tuesday?",
  "Yes, the team confirmed coverage this morning.",
);

export const Published: Story = {
  render: (args) => <DiscussionPage {...args} comments={useStoryComments(currentUser, conversation)} />,
};

const draft = {
  state: "draft" as const,
  updatedAt: "2026-09-02T14:00:00Z",
  onPublish: fn(),
  onDiscard: fn(async () => {}),
};

export const Draft: Story = { args: { draft } };

export const Scheduled: Story = {
  args: { draft: { ...draft, state: "scheduled", scheduledAt: "2026-09-03T14:00:00Z" } },
};
