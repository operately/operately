import { useTranslation } from "react-i18next";
import React, { useMemo } from "react";
import { compareIds } from "../utils/ids";
import { TimelineItem } from "./TimelineItem";
import { CommentInput } from "../CommentSection/CommentInput";
import * as Types from "./types";
import { TimelineSkeleton } from "./TimelineSkeleton";

export namespace Timeline {
  export type MilestoneActivity = Types.MilestoneActivity;

  export type Comment = Types.Comment;

  export type Props = Types.TimelineProps;
}

export function Timeline({
  isLoading,
  items,
  currentUser,
  canComment,
  commentParentType,
  onAddComment,
  onEditComment,
  onDeleteComment,
  onAddReaction,
  onRemoveReaction,
  richTextHandlers,
  filters,
  commentNotificationInfo,
  commentDraftKey,
  formattedTimePreferences,
}: Timeline.Props) {
  const filteredItems = useMemo(() => visibleTimelineItems(items, filters), [items, filters]);

  const mockForm = useMemo(
    () => ({
      items: [],
      submitting: false,
      postComment: onAddComment || (() => {}),
      editComment: onEditComment || (() => {}),
      addReaction: onAddReaction,
      removeReaction: onRemoveReaction,
      commentDraftKey,
      editCommentDraftKey: (commentId: string) =>
        commentDraftKey ? `${commentDraftKey}:edit-comment:${commentId}` : undefined,
    }),
    [onAddComment, onEditComment, onAddReaction, onRemoveReaction, commentDraftKey],
  );

  if (isLoading) return <TimelineSkeleton />;

  return (
    <div className="flex flex-col">
      {filteredItems.length === 0 ? (
        <EmptyTimeline />
      ) : (
        filteredItems.map((item, index) => (
          <TimelineItem
            key={getItemKey(item, index)}
            item={item}
            currentUser={currentUser}
            canComment={canComment}
            commentParentType={commentParentType}
            onEditComment={onEditComment}
            onDeleteComment={onDeleteComment}
            richTextHandlers={richTextHandlers}
            commentDraftKey={commentDraftKey}
            onAddReaction={onAddReaction}
            onRemoveReaction={onRemoveReaction}
            formattedTimePreferences={formattedTimePreferences}
          />
        ))
      )}

      {canComment && (
        <CommentInput
          form={mockForm}
          currentUser={currentUser}
          richTextHandlers={richTextHandlers}
          notificationInfo={commentNotificationInfo}
        />
      )}
    </div>
  );
}

function matchesFilters(item: Types.TimelineItem, filters?: Types.TimelineFilters) {
  if (!filters) return true;
  if (item.type === "comment" ? !filters.showComments : !filters.showActivities) return false;

  if (filters.authorFilter?.length) {
    const author = item.type === "acknowledgment" ? item.value : item.value.author;
    if (!filters.authorFilter.includes(author.id)) return false;
  }

  if (filters.dateRange) {
    const time = Date.parse(item.type === "acknowledgment" ? item.insertedAt : item.value.insertedAt);
    if (time < Date.parse(filters.dateRange.start) || time > Date.parse(filters.dateRange.end)) return false;
  }

  return true;
}

// Only a task timeline guarantees that adjacent changes belong to the same task.
function visibleTimelineItems(items: Types.TimelineItem[], filters?: Types.TimelineFilters): Types.TimelineItem[] {
  const grouped: Types.TimelineItem[] = [];
  for (const [index, item] of items.entries()) {
    if (!matchesFilters(item, filters)) continue;
    const previous = items[index - 1];
    if (
      previous === grouped.at(-1) &&
      previous?.type === "task-activity" &&
      item.type === "task-activity" &&
      isSelfAssignmentAndStatus(previous.value, item.value)
    ) {
      grouped.pop();
      grouped.push({ type: "task-activity", value: { ...item.value, selfAssigned: true } });
    } else {
      grouped.push(item);
    }
  }
  return grouped;
}

function isSelfAssignmentAndStatus(
  first: Types.TaskActivity,
  next: Types.TaskActivity,
): next is Types.TaskStatusChangeActivity {
  if (first.page !== "task" || next.page !== "task") return false;
  if (first.type !== "task_assignee_updating" || first.action !== "assigned") return false;
  if (next.type !== "task_status_updating" || !next.toStatus) return false;
  if (!compareIds(first.author.id, first.assignee.id) || !compareIds(first.author.id, next.author.id)) return false;

  const elapsed = Date.parse(next.insertedAt) - Date.parse(first.insertedAt);
  return elapsed >= 0 && elapsed <= 60_000;
}

function EmptyTimeline() {
  const { t } = useTranslation();
  return (
    <div className="flex flex-col items-center justify-center py-12 text-center">
      <div className="text-content-dimmed text-lg mb-2">{t("No activity yet")}</div>
      <div className="text-content-dimmed text-sm">{t("Comments and task updates will appear here")}</div>
    </div>
  );
}

function getItemKey(item: Types.TimelineItem, index: number) {
  return `${item.type}-${item.value.id || index}`;
}
