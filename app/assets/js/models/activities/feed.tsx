import i18n from "@/i18n";
import {
  Activity,
  ActivityContentTaskAdding,
  ActivityContentTaskAssigneeUpdating,
  ActivityContentTaskCommentDeleting,
  ActivityContentTaskDescriptionChange,
  ActivityContentTaskDueDateUpdating,
  ActivityContentTaskMilestoneUpdating,
  ActivityContentTaskNameUpdating,
  ActivityContentTaskStatusUpdating,
  ActivityContentTaskArchiveUpdating,
} from "@/api";
import { compareIds, Paths } from "@/routes/paths";
import {
  MilestoneActivity,
  TaskAssignmentActivity,
  TaskCreationActivity,
  TaskDescriptionActivity,
  TaskDueDateActivity,
  TaskMilestoneActivity,
  TaskStatusChangeActivity,
  TaskArchiveActivity,
  TaskTitleActivity,
} from "turboui";
import { parseContextualDate } from "../contextualDates";
import { parseMilestoneForTurboUi } from "../milestones";
import { parsePersonForTurboUi } from "../people";
import * as Tasks from "../tasks";

export const TASK_ACTIVITY_TYPES = [
  "task_adding",
  "task_name_updating",
  "task_description_change",
  "task_assignee_updating",
  "task_comment_deleting",
  "task_due_date_updating",
  "task_milestone_updating",
  "task_status_updating",
  "task_archive_updating",
];

export const MILESTONE_ACTIVITY_TYPES = [
  "task_adding",
  "task_status_updating",
  "project_milestone_creation",
  "milestone_description_updating",
  "milestone_title_updating",
  "milestone_due_date_updating",
];

type PageContext = "task" | "milestone";

const SUPPORTED_ACTIVITY_TYPES_BY_CONTEXT: Record<PageContext, string[]> = {
  task: TASK_ACTIVITY_TYPES,
  milestone: MILESTONE_ACTIVITY_TYPES,
};

type TurboUiPerson = NonNullable<ReturnType<typeof parsePersonForTurboUi>>;

export function parseActivitiesForTurboUi(paths: Paths, activities: Activity[], pageContext: PageContext) {
  const supportedActivityTypes = SUPPORTED_ACTIVITY_TYPES_BY_CONTEXT[pageContext];

  return activities
    .filter((activity) => supportedActivityTypes.includes(activity.action))
    .map((activity) => parseActivityForTurboUi(paths, activity, pageContext))
    .filter((activity) => activity !== null);
}

function parseActivityForTurboUi(paths: Paths, activity: Activity, pageContext: PageContext) {
  const author = parsePersonForTurboUi(paths, activity.author);

  if (!author) return null;

  switch (activity.action) {
    case "task_adding":
      return parseTaskCreationActivity(author, activity, pageContext);
    case "task_name_updating":
      return parseTaskNameUpdatingActivity(
        author,
        activity,
        activity.content as ActivityContentTaskNameUpdating,
        pageContext,
      );
    case "task_description_change":
      return parseTaskDescriptionChangeActivity(
        author,
        activity,
        activity.content as ActivityContentTaskDescriptionChange,
        pageContext,
      );
    case "task_assignee_updating":
      return parseTaskAssigneeUpdatingActivity(
        paths,
        author,
        activity,
        activity.content as ActivityContentTaskAssigneeUpdating,
        pageContext,
      );
    case "task_comment_deleting":
      return parseTaskCommentDeletingActivity(
        author,
        activity,
        activity.content as ActivityContentTaskCommentDeleting,
        pageContext,
      );
    case "task_due_date_updating":
      return parseTaskDueDateUpdatingActivity(
        author,
        activity,
        activity.content as ActivityContentTaskDueDateUpdating,
        pageContext,
      );
    case "task_milestone_updating":
      return parseTaskMilestoneUpdatingActivity(
        paths,
        author,
        activity,
        activity.content as ActivityContentTaskMilestoneUpdating,
        pageContext,
      );
    case "task_archive_updating": {
      const content = activity.content as ActivityContentTaskArchiveUpdating;
      return {
        id: activity.id,
        type: "task_archive_updating",
        author,
        insertedAt: activity.insertedAt,
        archived: content.archived,
        taskName: content.name,
        page: pageContext,
      } satisfies TaskArchiveActivity;
    }
    case "task_status_updating":
      return parseTaskStatusUpdatingActivity(
        author,
        activity,
        activity.content as ActivityContentTaskStatusUpdating,
        pageContext,
      );

    case "project_milestone_creation":
    case "milestone_description_updating":
    case "milestone_title_updating":
    case "milestone_due_date_updating":
      return parseMilestoneActivity(author, activity);

    default:
      return null;
  }
}

function parseTaskCommentDeletingActivity(
  author: TurboUiPerson,
  activity: Activity,
  content: ActivityContentTaskCommentDeleting,
  pageContext: PageContext,
) {
  return {
    id: activity.id,
    type: "task_comment_deleting" as const,
    author,
    insertedAt: activity.insertedAt,
    taskName: content.task?.name || content.taskName || i18n.t("a task"),
    page: pageContext,
  };
}

function parseTaskCreationActivity(
  author: TurboUiPerson,
  activity: Activity,
  pageContext: PageContext,
): TaskCreationActivity {
  const { taskName } = activity.content as ActivityContentTaskAdding;

  return {
    id: activity.id,
    type: "task_adding",
    author,
    insertedAt: activity.insertedAt,
    taskName: taskName,
    page: pageContext,
  };
}

function parseTaskNameUpdatingActivity(
  author: TurboUiPerson,
  activity: Activity,
  content: ActivityContentTaskNameUpdating,
  pageContext: PageContext,
): TaskTitleActivity {
  return {
    id: activity.id,
    type: "task_name_updating",
    author,
    insertedAt: activity.insertedAt,
    fromTitle: content.oldName,
    toTitle: content.newName,
    page: pageContext,
  };
}

function parseTaskDescriptionChangeActivity(
  author: TurboUiPerson,
  activity: Activity,
  content: ActivityContentTaskDescriptionChange,
  pageContext: PageContext,
): TaskDescriptionActivity {
  return {
    id: activity.id,
    type: "task_description_change",
    author,
    insertedAt: activity.insertedAt,
    hasContent: content.hasDescription,
    taskName: content.task?.name || i18n.t("a task"),
    page: pageContext,
  };
}

function parseTaskAssigneeUpdatingActivity(
  paths: Paths,
  author: TurboUiPerson,
  activity: Activity,
  content: ActivityContentTaskAssigneeUpdating,
  pageContext: PageContext,
): TaskAssignmentActivity | null {
  const addedAssignee = content.addedAssignees?.[0] || content.newAssignee;
  const removedAssignee = content.removedAssignees?.[0] || content.oldAssignee;
  const changedAssigneeCount = (content.addedAssignees?.length || 0) + (content.removedAssignees?.length || 0);

  if (changedAssigneeCount > 1) return null;

  const assignee = parsePersonForTurboUi(paths, addedAssignee || removedAssignee);

  if (!assignee) return null;

  return {
    id: activity.id,
    type: "task_assignee_updating",
    author,
    insertedAt: activity.insertedAt,
    assignee,
    action: addedAssignee ? "assigned" : "unassigned",
    taskName: content.task?.name || i18n.t("a task"),
    page: pageContext,
  };
}

function parseTaskDueDateUpdatingActivity(
  author: TurboUiPerson,
  activity: Activity,
  content: ActivityContentTaskDueDateUpdating,
  pageContext: PageContext,
): TaskDueDateActivity {
  return {
    id: activity.id,
    type: "task_due_date_updating",
    author,
    insertedAt: activity.insertedAt,
    fromDueDate: parseContextualDate(content.oldDueDate),
    toDueDate: parseContextualDate(content.newDueDate),
    taskName: content.taskName || "",
    page: pageContext,
  };
}

function parseTaskMilestoneUpdatingActivity(
  paths: Paths,
  author: TurboUiPerson,
  activity: Activity,
  content: ActivityContentTaskMilestoneUpdating,
  pageContext: PageContext,
): TaskMilestoneActivity | null {
  if (compareIds(content.newMilestone?.id, content.oldMilestone?.id)) {
    return null;
  }

  // If both milestones are null (deleted), we cannot display this activity
  if (!content.newMilestone && !content.oldMilestone) {
    return null;
  }

  return {
    id: activity.id,
    type: "task_milestone_updating",
    author,
    insertedAt: activity.insertedAt,
    milestone: content.newMilestone
      ? parseMilestoneForTurboUi(paths, content.newMilestone)
      : parseMilestoneForTurboUi(paths, content.oldMilestone!),
    action: content.newMilestone ? "attached" : "detached",
    taskName: content.task?.name || "",
    page: pageContext,
  };
}

function parseTaskStatusUpdatingActivity(
  author: TurboUiPerson,
  activity: Activity,
  content: ActivityContentTaskStatusUpdating,
  pageContext: PageContext,
): TaskStatusChangeActivity | null {
  const fromStatus = Tasks.parseTaskStatusForTurboUi(content.oldStatus);
  const toStatus = Tasks.parseTaskStatusForTurboUi(content.newStatus);

  if (pageContext === "milestone" && (!isCompletedStatus(toStatus) || isCompletedStatus(fromStatus))) {
    return null;
  }

  return {
    id: activity.id,
    type: "task_status_updating",
    author,
    insertedAt: activity.insertedAt,
    fromStatus,
    toStatus,
    taskName: content.name || "",
    page: pageContext,
  };
}

function isCompletedStatus(status: TaskStatusChangeActivity["toStatus"]): boolean {
  return status?.closed === true && status.color === "green";
}

function parseMilestoneActivity(author: TurboUiPerson, activity: Activity): MilestoneActivity | null {
  try {
    const type = findMilestoneActivityType(activity.action);

    return {
      id: activity.id,
      type,
      author,
      insertedAt: activity.insertedAt,
    };
  } catch (error) {
    console.error(error);
    return null;
  }
}

function findMilestoneActivityType(action: string): MilestoneActivity["type"] {
  switch (action) {
    case "project_milestone_creation":
      return "project_milestone_creation";
    case "milestone_description_updating":
      return "milestone_description_updating";
    case "milestone_title_updating":
    case "milestone_due_date_updating":
      return "milestone_update";
    default:
      throw new Error(`Invalid milestone activity action: ${action}`);
  }
}
