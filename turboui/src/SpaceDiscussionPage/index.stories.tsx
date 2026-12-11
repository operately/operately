import type { Meta, StoryObj } from "@storybook/react-vite";
import { fn } from "storybook/test";

import { defaultFormattedTimePreferences } from "../FormattedTime";
import { IconEdit, IconTrash } from "../icons";
import { asApiPerson, asSubscriber, genPerson } from "../utils/storybook/genPeople";
import { asRichText } from "../utils/storybook/richContent";
import { createMockRichTextHandlers } from "../utils/storybook/richEditor";
import { SpaceDiscussionPage } from ".";

const person = genPerson();
const subscriber = asSubscriber(person, { isSubscribed: true });
const richTextHandlers = createMockRichTextHandlers();
const discussion: SpaceDiscussionPage.Props["discussion"] = {
  title: "Launch checklist",
  author: asApiPerson(person),
  body: JSON.stringify(asRichText("Please review the launch checklist before Friday.")),
  state: "published",
  insertedAt: "2026-05-13T12:00:00Z",
  updatedAt: "2026-05-13T12:00:00Z",
  publishedAt: "2026-05-13T12:00:00Z",
};
const editPath = "/spaces/product/discussions/launch-checklist/edit";
const editOption = {
  type: "link",
  icon: IconEdit,
  label: "Edit",
  link: editPath,
  keepOutsideOnBigScreen: true,
} as const;

const meta = {
  title: "Pages/SpaceDiscussionPage",
  component: SpaceDiscussionPage,
  parameters: { layout: "fullscreen" },
  args: {
    discussion,
    navigation: [
      { to: "/spaces/product", label: "Product" },
      { to: "/spaces/product/discussions", label: "Discussions" },
    ],
    options: [editOption, { type: "action", icon: IconTrash, label: "Delete", onClick: fn() }],
    reactions: { reactions: [{ id: "reaction-1", person, emoji: "👍" }], onAddReaction: fn() },
    comments: {
      items: [],
      currentUser: person,
      canComment: true,
      onAddComment: fn(),
      onEditComment: fn(),
      richTextHandlers,
      formattedTimePreferences: defaultFormattedTimePreferences,
    },
    subscriptions: {
      subscribers: [subscriber],
      subscribedPeople: [subscriber],
      isCurrentUserSubscribed: true,
      resourceName: "discussion",
      onSubscribe: fn(),
      onUnsubscribe: fn(),
      onEditSubscribers: fn(),
      canEditSubscribers: true,
    },
    taskList: richTextHandlers.taskList,
    mentionedPersonLookup: richTextHandlers.mentionedPersonLookup,
    formattedTimePreferences: defaultFormattedTimePreferences,
  },
} satisfies Meta<typeof SpaceDiscussionPage>;

export default meta;
type Story = StoryObj<typeof meta>;

export const Published: Story = {};

export const Draft: Story = {
  args: {
    discussion: { ...discussion, state: "draft", publishedAt: null },
    options: [editOption],
    draftActions: { editPath, onPublish: fn() },
    discardDraft: { onDiscard: fn(async () => {}), onSuccess: fn() },
  },
};

export const Scheduled: Story = {
  args: {
    ...Draft.args,
    discussion: { ...discussion, state: "scheduled", publishedAt: null, scheduledAt: "2026-05-15T12:00:00Z" },
  },
};
