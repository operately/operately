import React from "react";
import { useQuery } from "@tanstack/react-query";
import { useTranslation } from "react-i18next";
import { showErrorToast, TaskBoard, type TaskPage, TaskSlideIn } from "turboui";

import Api, { type Person, type Task } from "@/api";
import { useMe } from "@/contexts/CurrentCompanyContext";
import { useRichTextHandlers } from "@/hooks/useRichTextHandlers";
import { useMilestones } from "@/models/milestones/useMilestones";
import { parsePeopleForTurboUi } from "@/models/people";
import { useProjectSearch } from "@/models/projects";
import { useSpaceSearch } from "@/models/spaces";
import * as Tasks from "@/models/tasks";
import { usePaths } from "@/routes/paths";

interface SlideInProps {
  taskId: string;
  close: () => void;
  parent?: TaskPage.Parent;
}

export function ProfileTaskSlideIn({ taskId, close, parent }: SlideInProps) {
  const { t } = useTranslation();
  const query = useQuery(
    Api.tasks.getQueryOptions({
      id: taskId,
      includeAssignees: true,
      includeCreator: true,
      includeMilestone: true,
      includeProject: true,
      includePermissions: true,
      includeSubscriptionList: true,
      includeAvailableStatuses: true,
    }),
  );
  const task = query.data?.task;
  const backendTasks = React.useMemo(() => (task ? [task] : []), [task]);
  const refresh = async () => {
    await query.refetch();
  };
  const props = { backendTasks, close, refresh, parent };
  if (task?.project) return <ProjectTask {...props} task={task} projectId={task.project.id} />;
  if (task?.type === "space" && task.spaceId && task.boardId) {
    return <SpaceTask {...props} task={task} spaceId={task.spaceId} boardId={task.boardId} />;
  }
  return (
    <TaskSlideIn
      isOpen
      onClose={close}
      taskPageProps={null}
      fallback={query.isPending ? t("Loading...") : t("Error")}
    />
  );
}

interface TaskProps {
  parent?: TaskPage.Parent;
  task: Task;
  backendTasks: Task[];
  close: () => void;
  refresh: () => Promise<void>;
}

function ProjectTask(props: TaskProps & { projectId: string }) {
  const { t } = useTranslation();
  const { milestones, search } = useMilestones(props.projectId);
  const actions = Tasks.useProjectTasksForTurboUi({
    backendTasks: props.backendTasks,
    projectId: props.projectId,
    milestones,
  });
  const updateMilestone = Tasks.useUpdateTaskMilestone();
  return (
    <TaskDetails
      {...props}
      scope={{ type: "project", id: props.projectId }}
      actions={actions}
      milestones={milestones}
      onMilestoneSearch={search}
      onMilestoneChange={(taskId, milestone) =>
        updateMilestone.mutate(
          { taskId, milestoneId: milestone?.id ?? null },
          { onError: () => showErrorToast(t("Error"), t("Failed to update milestone.")) },
        )
      }
    />
  );
}

function SpaceTask(props: TaskProps & { spaceId: string; boardId: string }) {
  const { t } = useTranslation();
  const board = useQuery(Api.tasks.getBoardQueryOptions({ spaceId: props.spaceId, boardId: props.boardId }));
  const actions = Tasks.useSpaceTasksForTurboUi({
    backendTasks: props.backendTasks,
    space: { id: props.spaceId },
    boardId: props.boardId,
  });
  if (!board.data)
    return (
      <TaskSlideIn
        isOpen
        onClose={props.close}
        taskPageProps={null}
        fallback={board.isPending ? t("Loading...") : t("Error")}
      />
    );
  return (
    <TaskDetails
      {...props}
      scope={{ type: "space", id: props.spaceId }}
      actions={actions}
      boardArchived={Boolean(board.data.board.archivedAt)}
    />
  );
}

type TaskActions = Pick<
  ReturnType<typeof Tasks.useSpaceTasksForTurboUi>,
  | "tasks"
  | "updateTaskName"
  | "updateTaskAssignee"
  | "updateTaskDueDate"
  | "updateTaskReminders"
  | "updateTaskStatus"
  | "updateTaskDescription"
>;

function TaskDetails({
  task,
  parent,
  scope,
  actions,
  backendTasks,
  close,
  refresh,
  boardArchived,
  milestones,
  onMilestoneChange,
  onMilestoneSearch,
}: TaskProps & {
  scope: { type: "project" | "space"; id: string };
  actions: TaskActions;
  boardArchived?: boolean;
  milestones?: TaskBoard.Milestone[];
  onMilestoneChange?: (taskId: string, milestone: TaskBoard.Milestone | null) => void;
  onMilestoneSearch?: (query: string) => Promise<void>;
}) {
  const { t } = useTranslation();
  const paths = usePaths();
  const currentUser = useMe();
  const projectSearch = useProjectSearch({ accessLevel: "edit_access", activeOnly: true });
  const spaceSearch = useSpaceSearch({ accessLevel: "edit_access", withTasksEnabledOnly: true });
  const assignees = Tasks.useTaskAssigneeSearch<Person>(scope);
  const richTextHandlers = useRichTextHandlers({ scope, taskList: null });
  const remove = Tasks.useDeleteTask("active");
  const { getTaskPageProps, ...taskChanges } = Tasks.useTaskSlideInProps({
    backendTasks,
    paths,
    currentUser,
    tasks: actions.tasks,
    variant: scope.type === "project" ? "project-task" : "space-task",
    commentEntityType: scope.type === "project" ? "project_task" : "space_task",
    canEdit: Boolean(task.permissions?.canEdit),
    canComment: Boolean(task.permissions?.canComment),
    boardArchived,
    projectSearch,
    spaceSearch,
    onRefresh: refresh,
    onTaskNameChange: actions.updateTaskName,
    onTaskAssigneeChange: actions.updateTaskAssignee,
    onTaskDueDateChange: actions.updateTaskDueDate,
    onTaskRemindersChange: actions.updateTaskReminders,
    onTaskStatusChange: actions.updateTaskStatus,
    onTaskDescriptionChange: actions.updateTaskDescription,
  });
  const details = getTaskPageProps(task.id, {
    ...taskChanges,
    tasks: actions.tasks,
    statuses: Tasks.parseTaskStatusesForTurboUi(task.availableStatuses),
    assigneePersonSearch: {
      ...assignees,
      people: parsePeopleForTurboUi(paths, assignees.people),
    },
    richTextHandlers,
    milestones,
    onTaskMilestoneChange: onMilestoneChange,
    onMilestoneSearch,
    onTaskDelete: async (taskId: string) => {
      try {
        await remove.mutateAsync({ taskId, type: scope.type });
        close();
      } catch {
        showErrorToast(t("Error"), t("Failed to delete task."));
      }
    },
  });
  return <TaskSlideIn isOpen onClose={close} taskPageProps={details && { ...details, parent }} />;
}
