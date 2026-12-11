import type { Meta, StoryObj } from "@storybook/react-vite";
import React, { useState } from "react";
import { fn } from "storybook/test";

import type { Comment } from "../CommentSection";
import { defaultFormattedTimePreferences } from "../FormattedTime";
import { IconEdit, IconTrash } from "../icons";
import type { Reactions } from "../Reactions";
import { asApiPerson, asSubscriber, genPeople, genPerson } from "../utils/storybook/genPeople";
import { asRichText } from "../utils/storybook/richContent";
import { createMockRichTextHandlers } from "../utils/storybook/richEditor";
import { SpaceDiscussionPage } from ".";

const person = genPerson();
const subscriptionCandidates = [person, ...genPeople(3).filter((candidate) => candidate.id !== person.id)];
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
const discardDiscussion = fn(async () => {});

function InteractiveDiscussion({ discussion: initialDiscussion, ...props }: SpaceDiscussionPage.Props) {
  const [publishedAt, setPublishedAt] = useState<string | null>(null);
  const [isRemoved, setIsRemoved] = useState(false);
  const [reactions, setReactions] = useState<Reactions.Reaction[]>([{ id: "reaction-1", person, emoji: "👍" }]);
  const [comments, setComments] = useState<Comment[]>([]);
  const [subscriberIds, setSubscriberIds] = useState([person.id]);

  const discussion: SpaceDiscussionPage.Props["discussion"] = publishedAt
    ? { ...initialDiscussion, state: "published", publishedAt, scheduledAt: null }
    : initialDiscussion;
  const subscribers = subscriptionCandidates.map((candidate) =>
    asSubscriber(candidate, { isSubscribed: subscriberIds.includes(candidate.id) }),
  );
  const removeDiscussion = () => setIsRemoved(true);

  if (isRemoved) return <p className="p-6">This discussion was removed.</p>;

  return (
    <SpaceDiscussionPage
      {...props}
      discussion={discussion}
      options={
        discussion.state === "published"
          ? [editOption, { type: "action", icon: IconTrash, label: "Delete", onClick: removeDiscussion }]
          : [editOption]
      }
      draftActions={{
        editPath,
        onPublish: () => setPublishedAt(new Date().toISOString()),
      }}
      discardDraft={{ onDiscard: discardDiscussion, onSuccess: removeDiscussion }}
      reactions={{
        reactions,
        currentPersonId: person.id,
        onAddReaction: (emoji) => {
          const reaction = { id: crypto.randomUUID(), person, emoji };
          setReactions((items) => [...items, reaction]);
        },
        onRemoveReaction: (id) => setReactions((items) => items.filter((reaction) => reaction.id !== id)),
      }}
      comments={{
        items: comments.map((comment) => ({ type: "comment", value: comment })),
        currentUser: person,
        canComment: true,
        onAddComment: (content) => {
          const comment: Comment = {
            id: crypto.randomUUID(),
            content: JSON.stringify(content),
            author: person,
            insertedAt: new Date().toISOString(),
            reactions: [],
          };
          setComments((items) => [...items, comment]);
          return true;
        },
        onEditComment: (id, content) => {
          setComments((items) =>
            items.map((comment) => (comment.id === id ? { ...comment, content: JSON.stringify(content) } : comment)),
          );
          return true;
        },
        onDeleteComment: (id) => setComments((items) => items.filter((comment) => comment.id !== id)),
        richTextHandlers,
        formattedTimePreferences: props.formattedTimePreferences,
      }}
      subscriptions={{
        subscribers,
        subscribedPeople: subscribers.filter((subscriber) => subscriber.isSubscribed),
        isCurrentUserSubscribed: subscriberIds.includes(person.id),
        resourceName: "discussion",
        onSubscribe: () => setSubscriberIds((ids) => [...ids, person.id]),
        onUnsubscribe: () => setSubscriberIds((ids) => ids.filter((id) => id !== person.id)),
        onEditSubscribers: setSubscriberIds,
        canEditSubscribers: true,
      }}
    />
  );
}

const meta = {
  title: "Pages/SpaceDiscussionPage",
  component: SpaceDiscussionPage,
  parameters: { layout: "fullscreen" },
  render: (args) => <InteractiveDiscussion key={args.discussion.state} {...args} />,
  args: {
    discussion,
    navigation: [
      { to: "/spaces/product", label: "Product" },
      { to: "/spaces/product/discussions", label: "Discussions" },
    ],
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
  },
};

export const Scheduled: Story = {
  args: {
    discussion: { ...discussion, state: "scheduled", publishedAt: null, scheduledAt: "2026-05-15T12:00:00Z" },
  },
};
