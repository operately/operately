import React from "react";
import type { Meta, StoryObj } from "@storybook/react-vite";

import { Page } from "../Page";
import { asRichText } from "../utils/storybook/richContent";
import { useStoryComments } from "../utils/storybook/useStoryComments";
import { CommentSection } from "./CommentSection";
import type { CommentSectionItem, CommentSectionProps, Person } from "./types";

const meta: Meta<typeof CommentSection> = {
  title: "Components/CommentSection",
  component: CommentSection,
  parameters: {
    layout: "fullscreen",
  },
  decorators: [
    (Story) => (
      <Page title="Comment Section" size="medium">
        <div className="p-6">
          <h2 className="font-bold mb-4">Comments</h2>
          <Story />
        </div>
      </Page>
    ),
  ],
};

export default meta;
type Story = StoryObj<typeof CommentSection>;

const mockUser: Person = {
  id: "1",
  fullName: "John Doe",
  avatarUrl: "https://i.pravatar.cc/150?img=1",
  profileLink: "/people/john-doe",
};

const mockAuthor: Person = {
  id: "2",
  fullName: "Jane Smith",
  avatarUrl: "https://i.pravatar.cc/150?img=2",
  profileLink: "/people/jane-smith",
};

const commentItem: CommentSectionItem = {
  type: "comment",
  value: {
    id: "comment-1",
    content: JSON.stringify(asRichText("This looks great! I think we should also consider the mobile experience.")),
    author: mockAuthor,
    insertedAt: new Date(Date.now() - 1800000).toISOString(),
    reactions: [
      { id: "reaction-1", emoji: "👍", person: mockUser },
      { id: "reaction-2", emoji: "🎉", person: mockAuthor },
    ],
  },
};

const acknowledgmentItem: CommentSectionItem = {
  type: "acknowledgment",
  value: mockUser,
  insertedAt: new Date(Date.now() - 900000).toISOString(),
};

const milestoneCompletedItem: CommentSectionItem = {
  type: "milestone-completed",
  value: {
    id: "milestone-activity-1",
    type: "milestone-completed",
    author: mockAuthor,
    insertedAt: new Date(Date.now() - 600000).toISOString(),
  },
};

const milestoneReopenedItem: CommentSectionItem = {
  type: "milestone-reopened",
  value: {
    id: "milestone-activity-2",
    type: "milestone-reopened",
    author: mockUser,
    insertedAt: new Date(Date.now() - 300000).toISOString(),
  },
};

function InteractiveCommentSection({ items: initialItems, ...props }: Partial<CommentSectionProps>) {
  const comments = useStoryComments(mockUser, initialItems ?? [commentItem]);
  return <CommentSection {...comments} {...props} />;
}

export const Empty: Story = {
  render: () => <InteractiveCommentSection items={[]} />,
};

export const WithComments: Story = {
  render: () => <InteractiveCommentSection items={[commentItem]} />,
};

export const Conversation: Story = {
  render: () => (
    <InteractiveCommentSection
      items={[
        commentItem,
        {
          type: "comment",
          value: {
            id: "reply",
            author: mockUser,
            insertedAt: new Date(Date.now() - 1200000).toISOString(),
            content: JSON.stringify(asRichText("I added the mobile layouts to the brief.")),
            reactions: [
              { id: "heart-1", emoji: "❤️", person: mockAuthor },
              { id: "heart-2", emoji: "❤️", person: mockUser },
            ],
          },
        },
        acknowledgmentItem,
        {
          type: "comment",
          value: {
            id: "follow-up",
            author: mockAuthor,
            insertedAt: new Date(Date.now() - 300000).toISOString(),
            content: JSON.stringify(asRichText("Thanks! I'll share these with the team.")),
            reactions: [],
          },
        },
      ]}
    />
  ),
};

export const WithAckAndMilestoneRows: Story = {
  render: () => (
    <InteractiveCommentSection
      items={[commentItem, acknowledgmentItem, milestoneCompletedItem, milestoneReopenedItem]}
      ackLabel="Retrospective"
    />
  ),
};

export const CannotComment: Story = {
  render: () => <InteractiveCommentSection items={[commentItem]} canComment={false} />,
};
