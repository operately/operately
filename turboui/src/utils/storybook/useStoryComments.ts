import { useState } from "react";
import type { Comment, CommentSectionItem, CommentSectionProps, Person } from "../../CommentSection";
import type { TimelineItem } from "../../Timeline/types";
import { defaultFormattedTimePreferences } from "../../FormattedTime";
import { createMockRichTextHandlers } from "./richEditor";
import { asRichText } from "./richContent";

export function exampleConversation(
  currentUser: Person,
  author: Person,
  question: string,
  reply: string,
): CommentSectionItem[] {
  return [
    {
      type: "comment",
      value: {
        id: "question",
        author,
        content: JSON.stringify(asRichText(question)),
        insertedAt: new Date(Date.now() - 3600000).toISOString(),
        reactions: [],
      },
    },
    {
      type: "comment",
      value: {
        id: "reply",
        author: currentUser,
        content: JSON.stringify(asRichText(reply)),
        insertedAt: new Date(Date.now() - 1800000).toISOString(),
        reactions: [{ id: "thanks", emoji: "❤️", person: author }],
      },
    },
  ];
}

export function useStoryComments(currentUser: Person, initialItems: CommentSectionItem[]): CommentSectionProps {
  return {
    ...useStoryFeed(currentUser, initialItems),
    richTextHandlers: createMockRichTextHandlers(),
    formattedTimePreferences: defaultFormattedTimePreferences,
  };
}

export function useStoryTimeline(currentUser: Person, initialItems: TimelineItem[]) {
  const { items, ...handlers } = useStoryFeed(currentUser, initialItems);
  return { ...handlers, timelineItems: items };
}

type CommentRow = Extract<CommentSectionItem, { type: "comment" }>;

function useStoryFeed<T extends TimelineItem | CommentSectionItem>(currentUser: Person, initialItems: T[]) {
  const [items, setItems] = useState<(T | CommentRow)[]>(initialItems);

  function updateComment(id: string, update: (comment: Comment) => Comment) {
    setItems((prev) =>
      prev.map((item) => {
        if (item.type !== "comment" || item.value.id !== id) return item;
        return { ...item, value: update(item.value) };
      }),
    );
  }

  return {
    currentUser,
    items,
    canComment: true,
    onAddComment(content: unknown) {
      const value = {
        id: crypto.randomUUID(),
        author: currentUser,
        content: JSON.stringify(content),
        insertedAt: new Date().toISOString(),
        reactions: [],
      };
      setItems((prev) => [...prev, { type: "comment", value }]);
      return true;
    },
    onEditComment(id: string, content: unknown) {
      updateComment(id, (comment) => ({ ...comment, content: JSON.stringify(content) }));
      return true;
    },
    onDeleteComment(id: string) {
      setItems((prev) => prev.filter((item) => item.type !== "comment" || item.value.id !== id));
    },
    onAddReaction(id: string, emoji: string) {
      const reaction = { id: crypto.randomUUID(), emoji, person: currentUser };
      updateComment(id, (comment) => {
        if (comment.reactions.some((r) => r.person.id === currentUser.id && r.emoji === emoji)) return comment;
        return { ...comment, reactions: [...comment.reactions, reaction] };
      });
    },
    onRemoveReaction(id: string, reactionId: string) {
      updateComment(id, (comment) => ({
        ...comment,
        reactions: comment.reactions.filter((r) => r.id !== reactionId),
      }));
    },
  };
}
