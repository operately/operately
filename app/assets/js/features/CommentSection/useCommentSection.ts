import { useMemo } from "react";
import Api, { type Comment, type CommentListEntityType, type Person } from "@/api";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { useMe } from "@/contexts/CurrentCompanyContext";
import { usePaths, compareIds, idWithoutComments } from "@/routes/paths";
import { useFormattedTimePreferences } from "@/hooks/useFormattedTimePreferences";
import { useRichTextHandlers } from "@/hooks/useRichTextHandlers";
import * as Comments from "@/models/comments";
import { parsePersonForTurboUi, type SearchScope } from "@/models/people";
import { useReadNotifications } from "@/models/notifications/notificationLifecycle";
import { type CommentQueryInvalidator } from "@/models/comments/commentLifecycle";
import { mapCommentSectionItems } from "./mapCommentSectionItems";
import { type CommentSectionProps } from "turboui";

const EMPTY_COMMENTS: Comment[] = [];

interface UseCommentSectionOptions {
  entity: { id: string; type: CommentListEntityType };
  /** Preserve browser drafts when a resource changes its API type. */
  draftKeyPrefix?: string;
  mentionSearchScope: SearchScope;
  invalidateQueries: CommentQueryInvalidator;
  canComment: boolean;
  acknowledgedAt?: string | null;
  acknowledgedBy?: Person | null;
  ackLabel?: string;
}

/**
 * Builds CommentSection props with optimistic comments, reactions, and notification reads.
 * Callers supply the mention scope and invalidate the resource's comments and related cached data.
 */
export function useCommentSection(options: UseCommentSectionOptions): CommentSectionProps | null {
  const { entity, mentionSearchScope, invalidateQueries } = options;
  // Goal discussion drafts were saved under the bare thread ID before threads became messages.
  const draftId = options.draftKeyPrefix === "goal_discussion" ? idWithoutComments(entity.id) : entity.id;
  const draftKey = `${options.draftKeyPrefix ?? entity.type}:${draftId}`;
  const client = useQueryClient();
  const paths = usePaths();
  const me = useMe();
  const formattedTimePreferences = useFormattedTimePreferences();
  const readNotifications = useReadNotifications((queryClient) => invalidateQueries(queryClient, "none"));
  const query = useQuery(Api.comments.listQueryOptions({ entityId: entity.id, entityType: entity.type }));

  const comments = Comments.useOptimisticComments({
    taskId: entity.id,
    parentType: entity.type,
    initialComments: query.data?.comments ?? EMPTY_COMMENTS,
    invalidateQueries,
  });
  const richTextHandlers = useRichTextHandlers({
    taskList: null,
    scope: mentionSearchScope,
  });

  Comments.useReloadCommentsSignal(
    () => {
      void invalidateQueries(client, "active");
    },
    { resourceId: entity.id },
  );

  const items = useMemo(() => {
    // The API returns oldest first; optimistic comments are appended in submission order.
    let items: Comments.CommentItem[] = comments.comments.map((comment) => ({
      type: "comment" as const,
      insertedAt: new Date(comment.insertedAt ?? 0),
      value: comment,
    }));
    if (options.acknowledgedAt && options.acknowledgedBy) {
      items = Comments.insertAcknowledgement(items, options.acknowledgedAt, options.acknowledgedBy);
    }
    return mapCommentSectionItems(paths, items);
  }, [comments.comments, options.acknowledgedAt, options.acknowledgedBy, paths]);

  const currentUser = parsePersonForTurboUi(paths, me);

  if (query.error && !query.data) throw query.error;
  if (!currentUser) return null;

  return {
    items,
    currentUser,
    submitting: comments.isPending,
    canComment: options.canComment,
    onAddComment: comments.addComment,
    onEditComment: comments.editComment,
    onDeleteComment: comments.deleteComment,
    onAddReaction: comments.addReaction,
    onRemoveReaction: comments.removeReaction,
    richTextHandlers,
    formattedTimePreferences,
    commentParentType: entity.type,
    commentDraftKey: `${draftKey}:new-comment`,
    editCommentDraftKey: (id) => `${draftKey}:edit-comment:${id}`,
    ackLabel: options.ackLabel,
    onCommentVisible: async (id) => {
      const notification = comments.comments.find((c) => compareIds(c.id, id))?.notification;
      if (notification) await readNotifications([notification]);
    },
  };
}
