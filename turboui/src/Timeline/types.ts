import { DateField } from "../DateField";
import { Person, Comment, CommentNotificationInfo } from "../CommentSection/types";
import { Status } from "../TaskBoard/types";
import { RichTextHandlers } from "../RichContent/types";
import type { FormattedTimePreferences } from "../FormattedTime";

export type { Comment } from "../CommentSection/types";

export type TaskStatus = Status;

export type ActivityPageContext = "task" | "milestone";

export interface MilestoneActivity {
  id: string;
  type:
    | "milestone-completed"
    | "milestone-reopened"
    | "project_milestone_creation"
    | "milestone_description_updating"
    | "milestone_update"
    | "acknowledgment";
  author: Person;
  insertedAt: string;
  content?: string; // For activities that have descriptive content
}

// Task-specific activity types
export interface TaskAssignmentActivity {
  id: string;
  type: "task_assignee_updating";
  author: Person;
  insertedAt: string;
  assignee: Person;
  action: "assigned" | "unassigned";
  taskName: string;
  page: ActivityPageContext;
}

export interface TaskArchiveActivity {
  id: string;
  type: "task_archive_updating";
  author: Person;
  insertedAt: string;
  archived: boolean;
  taskName: string;
  page: ActivityPageContext;
}

export interface TaskStatusChangeActivity {
  id: string;
  type: "task_status_updating";
  author: Person;
  insertedAt: string;
  selfAssigned?: boolean;
  fromStatus: Status | null;
  toStatus: Status | null;
  taskName: string;
  page: ActivityPageContext;
  task?: Task;
}

export interface TaskMilestoneActivity {
  id: string;
  type: "task_milestone_updating";
  author: Person;
  insertedAt: string;
  milestone: Milestone;
  action: "attached" | "detached";
  taskName: string;
  page: ActivityPageContext;
}

export interface TaskPriorityActivity {
  id: string;
  type: "task-priority";
  author: Person;
  insertedAt: string;
  fromPriority: TaskPriority;
  toPriority: TaskPriority;
  taskName: string;
  page: ActivityPageContext;
}

export interface TaskDueDateActivity {
  id: string;
  type: "task_due_date_updating";
  author: Person;
  insertedAt: string;
  fromDueDate: DateField.ContextualDate | null;
  toDueDate: DateField.ContextualDate | null;
  taskName: string;
  page: ActivityPageContext;
}

export interface TaskDescriptionActivity {
  id: string;
  type: "task_description_change";
  author: Person;
  insertedAt: string;
  hasContent: boolean; // Whether description was added/updated vs removed
  taskName: string;
  page: ActivityPageContext;
}

export interface TaskCommentDeletionActivity {
  id: string;
  type: "task_comment_deleting";
  author: Person;
  insertedAt: string;
  taskName: string;
  page: ActivityPageContext;
}

export interface TaskTitleActivity {
  id: string;
  type: "task_name_updating";
  author: Person;
  insertedAt: string;
  fromTitle: string;
  toTitle: string;
  page: ActivityPageContext;
}

export interface TaskCreationActivity {
  id: string;
  type: "task_adding";
  author: Person;
  insertedAt: string;
  taskName: string;
  page: ActivityPageContext;
}

// Supporting types
export type TaskPriority = "low" | "normal" | "high" | "urgent";

export interface Milestone {
  id: string;
  name: string;
  dueDate: DateField.ContextualDate | null;
  status: "pending" | "done";
}

export interface Task {
  id: string;
  title: string;
  status?: Status;
}

// Union type for all activities
export type TaskActivity =
  | TaskAssignmentActivity
  | TaskStatusChangeActivity
  | TaskArchiveActivity
  | TaskMilestoneActivity
  | TaskPriorityActivity
  | TaskDueDateActivity
  | TaskDescriptionActivity
  | TaskCommentDeletionActivity
  | TaskTitleActivity
  | TaskCreationActivity;

// Timeline item types
export type TimelineItem =
  | {
      type: "comment";
      value: Comment;
    }
  | {
      type: "task-activity";
      value: TaskActivity;
    }
  | {
      type: "milestone-activity";
      value: MilestoneActivity;
    }
  | {
      type: "acknowledgment";
      value: Person;
      insertedAt: string;
    };

// Timeline component props
export interface TimelineProps {
  isLoading?: boolean;
  items: TimelineItem[];
  currentUser: Person;
  canComment: boolean;
  commentParentType: string;
  onAddComment: (content: any) => Promise<boolean | void> | boolean | void;
  onEditComment: (id: string, content: any) => Promise<boolean | void> | boolean | void;
  onDeleteComment: (id: string) => Promise<void> | void;
  onAddReaction?: (commentId: string, emoji: string) => void | Promise<void>;
  onRemoveReaction?: (commentId: string, reactionId: string) => void | Promise<void>;
  filters?: TimelineFilters;
  richTextHandlers: RichTextHandlers;
  commentNotificationInfo?: CommentNotificationInfo;
  commentDraftKey?: string;
  formattedTimePreferences: FormattedTimePreferences;
}

export interface TimelineFilters {
  showComments: boolean;
  showActivities: boolean;
  authorFilter?: string[];
  dateRange?: {
    start: string;
    end: string;
  };
}

export interface TimelineItemProps {
  item: TimelineItem;
  currentUser: Person;
  canComment: boolean;
  commentParentType: string;
  onEditComment: (id: string, content: any) => Promise<boolean | void> | boolean | void;
  onDeleteComment: (id: string) => Promise<void> | void;
  richTextHandlers: RichTextHandlers;
  commentDraftKey?: string;
  onAddReaction?: (commentId: string, emoji: string) => void | Promise<void>;
  onRemoveReaction?: (commentId: string, reactionId: string) => void | Promise<void>;
  formattedTimePreferences: FormattedTimePreferences;
}

// Activity component props
export interface TaskActivityProps {
  activity: TaskActivity;
  formattedTimePreferences: FormattedTimePreferences;
}

export interface ActivityProps {
  activity: MilestoneActivity;
  formattedTimePreferences: FormattedTimePreferences;
}

export interface AcknowledgmentProps {
  person: Person;
  ackAt: string;
  formattedTimePreferences: FormattedTimePreferences;
}
