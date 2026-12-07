import React, { useState } from "react";
import type { Meta, StoryObj } from "@storybook/react-vite";

import { SpaceKanbanPage } from "./index";
import * as Types from "../TaskBoard/types";
import { TaskPage } from "../TaskPage";
import {
  mockMilestones,
  mockPeople,
  mockTasks,
  PENDING_STATUS,
  IN_PROGRESS_STATUS,
  DONE_STATUS,
  CANCELED_STATUS,
} from "../TaskBoard/tests/mockData";
import { usePersonFieldSearch } from "../utils/storybook/usePersonFieldSearch";
import { createMockRichTextHandlers } from "../utils/storybook/richEditor";
import { useMockSubscriptions } from "../utils/storybook/subscriptions";
import { useMockTaskBoardActions } from "../utils/storybook/tasks";
import { defaultFormattedTimePreferences } from "../utils/storybook/formattedTime";
import type { TimelineItem as TimelineItemType } from "../Timeline/types";
import { Reactions } from "../Reactions";
import {
  asRichText,
  createActiveTaskTimeline,
  createComment,
  currentUser as mockCurrentUser,
} from "../TaskPage/mockData";

import type { KanbanStatus, TaskSlideInContext } from "../TaskBoard/KanbanView/types";

const normalizeRichText = (value: unknown) => {
  if (typeof value !== "string") return value;

  try {
    return JSON.parse(value);
  } catch {
    return value;
  }
};

const meta: Meta<typeof SpaceKanbanPage> = {
  title: "Pages/SpaceKanbanPage",
  component: SpaceKanbanPage,
  parameters: {
    layout: "fullscreen",
  },
};

export default meta;

type Story = StoryObj<typeof meta>;

const STATUSES: Types.Status[] = [PENDING_STATUS, IN_PROGRESS_STATUS, DONE_STATUS, CANCELED_STATUS];

const space = {
  id: "12345",
  name: "Demo Space",
  link: "#",
};

const filterTasksByMilestone = (tasks: Types.Task[], milestone: Types.Milestone | null) =>
  tasks.filter((task) => !task._isHelperTask && (milestone ? task.milestone?.id === milestone.id : !task.milestone));

const toTaskPagePerson = (person: Types.Person): TaskPage.Person => ({
  id: person.id,
  fullName: person.fullName,
  avatarUrl: person.avatarUrl,
  profileLink: "#",
});

const toTaskPageMilestone = (milestone: Types.Milestone): TaskPage.Milestone => ({
  id: milestone.id,
  name: milestone.name,
  dueDate: milestone.dueDate ?? null,
  status: milestone.status,
  link: milestone.link,
});

const commentCountFromTimeline = (items: TimelineItemType[]) => items.filter((i) => i.type === "comment").length;

const normalizeCommentContent = (content: any) => {
  if (!content) return asRichText("");

  if (typeof content !== "string") return content;

  try {
    return JSON.parse(content);
  } catch {
    return asRichText(content);
  }
};

const buildTaskPageProps = (
  taskId: string,
  ctx: TaskSlideInContext,
  subscriptions: TaskPage.Props["subscriptions"],
  opts: {
    timelineItems: TimelineItemType[];
    boardArchived?: boolean;
    canEdit: boolean;
    currentUser: NonNullable<TaskPage.ContentProps["currentUser"]>;
    onAddComment: (taskId: string, content: any) => void;
    onEditComment: (taskId: string, commentId: string, content: any) => void;
    onDeleteComment: (taskId: string, commentId: string) => void;
    onAddReaction: (taskId: string, commentId: string, emoji: string) => void;
    onRemoveReaction: (taskId: string, commentId: string, reactionId: string) => void;
  },
): TaskPage.ContentProps | null => {
  const task = ctx.tasks.find((t) => t.id === taskId);
  if (!task) return null;

  const assignees = (task.assignees || []).map(toTaskPagePerson);
  const milestone = task.milestone ? toTaskPageMilestone(task.milestone) : null;

  return {
    milestone,
    onMilestoneChange: (next) => {
      const resolved = next ? ((ctx.milestones ?? []).find((m) => m.id === next.id) ?? null) : null;
      ctx.onTaskMilestoneChange?.(taskId, resolved);
    },
    milestones: (ctx.milestones ?? []).map(toTaskPageMilestone),
    onMilestoneSearch: ctx.onMilestoneSearch ?? (async () => {}),
    variant: "space-task",

    name: task.title,
    onNameChange: async (newName) => {
      ctx.onTaskNameChange?.(taskId, newName);
      return true;
    },
    description: task.description,
    onDescriptionChange: async (newDescription) => {
      if (!ctx.onTaskDescriptionChange) return false;
      return ctx.onTaskDescriptionChange(taskId, newDescription);
    },
    status: task.status,
    onStatusChange: (newStatus) => ctx.onTaskStatusChange?.(taskId, newStatus),
    statusOptions: ctx.statuses as Types.Status[],
    onDueDateChange: (newDueDate) => ctx.onTaskDueDateChange?.(taskId, newDueDate),
    reminders: task.reminders ?? [],
    onRemindersChange: (newReminders) => ctx.onTaskRemindersChange?.(taskId, newReminders) ?? false,
    assignees,
    onAssigneesChange: (newAssignees) => ctx.onTaskAssigneeChange?.(taskId, newAssignees),

    createdAt: new Date(),
    createdBy: toTaskPagePerson(Object.values(mockPeople)[0]!),
    subscriptions,
    onDelete: async () => {
      await ctx.onTaskDelete?.(taskId);
    },
    onArchive: undefined,
    assigneePersonSearch: ctx.assigneePersonSearch!,
    richTextHandlers: ctx.richTextHandlers!,
    canEdit: opts.canEdit,
    boardArchived: opts.boardArchived,
    timelineItems: opts.timelineItems,
    currentUser: opts.currentUser,
    canComment: true,
    onAddComment: (content) => opts.onAddComment(taskId, content),
    onEditComment: (commentId, content) => opts.onEditComment(taskId, commentId, content),
    onDeleteComment: (commentId) => opts.onDeleteComment(taskId, commentId),
    onAddReaction: (commentId, emoji) => opts.onAddReaction(taskId, commentId, emoji),
    onRemoveReaction: (commentId, reactionId) => opts.onRemoveReaction(taskId, commentId, reactionId),
    timelineFilters: undefined,
    formattedTimePreferences: defaultFormattedTimePreferences,
  };
};

export const Default: Story = {
  render: (args: SpaceKanbanPage.Props) => {
    const statuses = args.statuses ?? STATUSES;
    const milestone = mockMilestones.q2Release;
    if (!milestone) return <div>Missing mock milestone data</div>;

    const initialTasks = (args.tasks ?? filterTasksByMilestone(mockTasks("space"), milestone)).map((task) => ({
      ...task,
      description: normalizeRichText(task.description),
    }));
    const [tasks, setTasks] = useState<Types.Task[]>(initialTasks);
    const [timelineByTaskId, setTimelineByTaskId] = useState<Record<string, TimelineItemType[]>>(() => {
      return initialTasks.reduce<Record<string, TimelineItemType[]>>((acc, task) => {
        acc[task.id] = createActiveTaskTimeline();
        return acc;
      }, {});
    });
    const assigneeSearch = usePersonFieldSearch(Object.values(mockPeople));
    const subscriptions = useMockSubscriptions({ entityType: "project_task" });
    const currentUser = mockCurrentUser;

    const taskActions = useMockTaskBoardActions({
      tasks,
      setTasks,
      statuses,
      subscriptions,
      currentUser,
    });

    const updateTimeline = React.useCallback(
      (taskId: string, updater: (prev: TimelineItemType[]) => TimelineItemType[]) => {
        setTimelineByTaskId((prev) => {
          const nextItems = updater(prev[taskId] ?? []);
          setTasks((prevTasks) => {
            const count = commentCountFromTimeline(nextItems);
            return prevTasks.map((t) => (t.id === taskId ? { ...t, hasComments: count > 0, commentCount: count } : t));
          });
          return { ...prev, [taskId]: nextItems };
        });
      },
      [setTasks],
    );

    const onAddComment = React.useCallback(
      (taskId: string, content: any) => {
        updateTimeline(taskId, (prev) => [...prev, createComment(currentUser, normalizeCommentContent(content), 0)]);
      },
      [currentUser, updateTimeline],
    );

    const onEditComment = React.useCallback(
      (taskId: string, commentId: string, content: any) => {
        updateTimeline(taskId, (prev) =>
          prev.map((item) => {
            if (item.type !== "comment") return item;
            if (item.value.id !== commentId) return item;
            return {
              ...item,
              value: {
                ...item.value,
                content: JSON.stringify(normalizeCommentContent(content)),
              },
            };
          }),
        );
      },
      [updateTimeline],
    );

    const onDeleteComment = React.useCallback(
      (taskId: string, commentId: string) => {
        updateTimeline(taskId, (prev) => prev.filter((i) => i.type !== "comment" || i.value.id !== commentId));
      },
      [updateTimeline],
    );

    const onAddReaction = React.useCallback(
      (taskId: string, commentId: string, emoji: string) => {
        updateTimeline(taskId, (prev) =>
          prev.map((item) => {
            if (item.type !== "comment") return item;
            if (item.value.id !== commentId) return item;

            const reaction: Reactions.Reaction = {
              id: `reaction-${Date.now()}-${Math.random()}`,
              emoji,
              person: currentUser,
            };

            return {
              ...item,
              value: {
                ...item.value,
                reactions: [...(item.value.reactions ?? []), reaction],
              },
            };
          }),
        );
      },
      [currentUser, updateTimeline],
    );

    const onRemoveReaction = React.useCallback(
      (taskId: string, commentId: string, reactionId: string) => {
        updateTimeline(taskId, (prev) =>
          prev.map((item) => {
            if (item.type !== "comment") return item;
            if (item.value.id !== commentId) return item;

            return {
              ...item,
              value: {
                ...item.value,
                reactions: (item.value.reactions ?? []).filter((r) => r.id !== reactionId),
              },
            };
          }),
        );
      },
      [updateTimeline],
    );

    return (
      <div className="relative h-screen bg-surface-base">
        <SpaceKanbanPage
          formattedTimePreferences={defaultFormattedTimePreferences}
          canEdit={args.canEdit ?? false}
          board={args.board ?? { name: "Tasks", archivedAt: null }}
          space={space}
          navigation={[{ to: "/spaces/demo-space", label: "Demo Space" }]}
          tasks={tasks}
          statuses={statuses}
          kanbanState={taskActions.kanbanState}
          getTaskPageProps={(taskId, ctx) =>
            buildTaskPageProps(taskId, ctx, subscriptions, {
              canEdit: args.canEdit ?? false,
              timelineItems: timelineByTaskId[taskId] ?? [],
              boardArchived: Boolean(args.board?.archivedAt),
              currentUser,
              onAddComment,
              onEditComment,
              onDeleteComment,
              onAddReaction,
              onRemoveReaction,
            })
          }
          assigneePersonSearch={assigneeSearch}
          richTextHandlers={createMockRichTextHandlers()}
          onTaskArchiveChange={async (id, archived) => {
            setTasks((tasks) =>
              tasks.map((task) => (task.id === id ? { ...task, archivedAt: archived ? new Date() : null } : task)),
            );
            return true;
          }}
          onTaskCreate={taskActions.onTaskCreate}
          onTaskNameChange={taskActions.onTaskNameChange}
          onTaskAssigneeChange={taskActions.onTaskAssigneeChange}
          onTaskDueDateChange={taskActions.onTaskDueDateChange}
          onTaskStatusChange={taskActions.onTaskStatusChange}
          onTaskDescriptionChange={async (taskId, description) => {
            setTasks((prev) =>
              prev.map((task) =>
                task.id === taskId
                  ? {
                      ...task,
                      description: normalizeRichText(description),
                      hasDescription: Boolean(description),
                    }
                  : task,
              ),
            );

            return true;
          }}
          onTaskDelete={taskActions.onTaskDelete}
          onTaskKanbanChange={(event) => {
            const nextIdsInOrder: string[] = [];

            (Object.keys(event.updatedKanbanState) as KanbanStatus[]).forEach((status) => {
              (event.updatedKanbanState[status] ?? []).forEach((id) => nextIdsInOrder.push(id));
            });

            const statusOption = statuses.find((s) => s.value === event.to.status) ?? null;

            setTasks((prev) => {
              const byId = new Map(prev.map((t) => [t.id, t] as const));
              const next = nextIdsInOrder.map((id) => {
                const task = byId.get(id);
                if (!task) return null;
                if (id !== event.taskId) return task;
                return {
                  ...task,
                  status: statusOption,
                };
              });

              const remaining = prev.filter((t) => !nextIdsInOrder.includes(t.id));
              return [...next.filter((t): t is Types.Task => Boolean(t)), ...remaining];
            });
          }}
        />
      </div>
    );
  },
};

const editorialStatuses = [
  { ...PENDING_STATUS, label: "Draft" },
  { ...IN_PROGRESS_STATUS, label: "In review" },
  { ...DONE_STATUS, label: "Published" },
];

function editorialTasks(): Types.Task[] {
  const today = new Date();
  const people = Object.values(mockPeople);
  return [
    ["Review customer stories and confirm all editorial changes before publication", 2],
    ["The monthly edit", 4],
    ["Meet the makers", 7],
    ["Field Notes", 11],
    ["Inside the new portal", 11],
    ["Check final links", 11],
    ["Release recap", 11],
    ["Reader questions", 15],
    ["The research reading list", 19],
    ["Interview the design team", 0],
    ["Draft next month's newsletter", 0],
  ].map(([title, day], index) => {
    const date = new Date(today.getFullYear(), today.getMonth(), Number(day));
    return {
      id: `editorial-${index}`,
      title: String(title),
      status: editorialStatuses[index % editorialStatuses.length] ?? null,
      description: null,
      link: "#",
      assignees: people.slice(0, index === 0 ? 3 : index % 5),
      milestone: null,
      dueDate: day ? { date, dateType: "day", value: String(day) } : null,
      type: "space",
    };
  });
}

export const ContentCalendar: Story = {
  ...Default,
  parameters: { reactRouter: { path: "/?taskDisplay=calendar" } },
  args: {
    canEdit: true,
    board: { name: "Editorial calendar", archivedAt: null },
    tasks: editorialTasks(),
    statuses: editorialStatuses,
  },
};

export const ReadOnlyCalendar: Story = {
  ...ContentCalendar,
  args: { ...ContentCalendar.args, canEdit: false },
};

export const EmptyCalendar: Story = {
  ...ContentCalendar,
  args: { ...ContentCalendar.args, tasks: [] },
};

export const Empty: Story = {
  ...Default,
  args: { tasks: [] },
};

export const OnlyOpenStatuses: Story = {
  ...Default,
  args: { tasks: [], statuses: [PENDING_STATUS, IN_PROGRESS_STATUS] },
};

export const WithStatusManagement: Story = {
  render: () => {
    const milestone = mockMilestones.q2Release;
    if (!milestone) return <div>Missing mock milestone data</div>;

    const initialTasks = filterTasksByMilestone(mockTasks("space"), milestone).map((task) => ({
      ...task,
      description: normalizeRichText(task.description),
    }));
    const [statuses, setStatuses] = useState<Types.Status[]>(STATUSES);
    const [tasks, setTasks] = useState<Types.Task[]>(initialTasks);
    const [timelineByTaskId, setTimelineByTaskId] = useState<Record<string, TimelineItemType[]>>(() => {
      return initialTasks.reduce<Record<string, TimelineItemType[]>>((acc, task) => {
        acc[task.id] = createActiveTaskTimeline();
        return acc;
      }, {});
    });
    const assigneeSearch = usePersonFieldSearch(Object.values(mockPeople));
    const subscriptions = useMockSubscriptions({ entityType: "project_task" });
    const currentUser = mockCurrentUser;

    const taskActions = useMockTaskBoardActions({
      tasks,
      setTasks,
      statuses,
      subscriptions,
      currentUser,
    });

    const updateTimeline = React.useCallback(
      (taskId: string, updater: (prev: TimelineItemType[]) => TimelineItemType[]) => {
        setTimelineByTaskId((prev) => {
          const nextItems = updater(prev[taskId] ?? []);
          setTasks((prevTasks) => {
            const count = commentCountFromTimeline(nextItems);
            return prevTasks.map((t) => (t.id === taskId ? { ...t, hasComments: count > 0, commentCount: count } : t));
          });
          return { ...prev, [taskId]: nextItems };
        });
      },
      [setTasks],
    );

    const onAddComment = React.useCallback(
      (taskId: string, content: any) => {
        updateTimeline(taskId, (prev) => [...prev, createComment(currentUser, normalizeCommentContent(content), 0)]);
      },
      [currentUser, updateTimeline],
    );

    const onEditComment = React.useCallback(
      (taskId: string, commentId: string, content: any) => {
        updateTimeline(taskId, (prev) =>
          prev.map((item) => {
            if (item.type !== "comment") return item;
            if (item.value.id !== commentId) return item;
            return {
              ...item,
              value: {
                ...item.value,
                content: JSON.stringify(normalizeCommentContent(content)),
              },
            };
          }),
        );
      },
      [updateTimeline],
    );

    const onDeleteComment = React.useCallback(
      (taskId: string, commentId: string) => {
        updateTimeline(taskId, (prev) => prev.filter((i) => i.type !== "comment" || i.value.id !== commentId));
      },
      [updateTimeline],
    );

    const onAddReaction = React.useCallback(
      (taskId: string, commentId: string, emoji: string) => {
        updateTimeline(taskId, (prev) =>
          prev.map((item) => {
            if (item.type !== "comment") return item;
            if (item.value.id !== commentId) return item;

            const reaction: Reactions.Reaction = {
              id: `reaction-${Date.now()}-${Math.random()}`,
              emoji,
              person: currentUser,
            };

            return {
              ...item,
              value: {
                ...item.value,
                reactions: [...(item.value.reactions ?? []), reaction],
              },
            };
          }),
        );
      },
      [currentUser, updateTimeline],
    );

    const onRemoveReaction = React.useCallback(
      (taskId: string, commentId: string, reactionId: string) => {
        updateTimeline(taskId, (prev) =>
          prev.map((item) => {
            if (item.type !== "comment") return item;
            if (item.value.id !== commentId) return item;

            return {
              ...item,
              value: {
                ...item.value,
                reactions: (item.value.reactions ?? []).filter((r) => r.id !== reactionId),
              },
            };
          }),
        );
      },
      [updateTimeline],
    );

    return (
      <div className="relative h-screen bg-surface-base">
        <SpaceKanbanPage
          formattedTimePreferences={defaultFormattedTimePreferences}
          board={{ name: "Tasks", archivedAt: null }}
          space={space}
          navigation={[{ to: "/spaces/demo-space", label: "Demo Space" }]}
          tasks={tasks}
          statuses={statuses}
          kanbanState={taskActions.kanbanState}
          getTaskPageProps={(taskId, ctx) =>
            buildTaskPageProps(taskId, ctx, subscriptions, {
              canEdit: true,
              timelineItems: timelineByTaskId[taskId] ?? [],
              currentUser,
              onAddComment,
              onEditComment,
              onDeleteComment,
              onAddReaction,
              onRemoveReaction,
            })
          }
          assigneePersonSearch={assigneeSearch}
          canEdit
          richTextHandlers={createMockRichTextHandlers()}
          onTaskNameChange={taskActions.onTaskNameChange}
          onStatusesChange={(data) => {
            const nextStatuses = data.nextStatuses;
            setStatuses(nextStatuses);
          }}
          onTaskCreate={taskActions.onTaskCreate}
          onTaskAssigneeChange={taskActions.onTaskAssigneeChange}
          onTaskDueDateChange={taskActions.onTaskDueDateChange}
          onTaskStatusChange={taskActions.onTaskStatusChange}
          onTaskDescriptionChange={async (taskId, description) => {
            setTasks((prev) =>
              prev.map((task) =>
                task.id === taskId
                  ? {
                      ...task,
                      description: normalizeRichText(description),
                      hasDescription: Boolean(description),
                    }
                  : task,
              ),
            );

            return true;
          }}
          onTaskDelete={taskActions.onTaskDelete}
          onTaskKanbanChange={(event) => {
            const nextIdsInOrder: string[] = [];

            (Object.keys(event.updatedKanbanState) as KanbanStatus[]).forEach((status) => {
              (event.updatedKanbanState[status] ?? []).forEach((id) => nextIdsInOrder.push(id));
            });

            const statusOption = statuses.find((s) => s.value === event.to.status) ?? null;

            setTasks((prev) => {
              const byId = new Map(prev.map((t) => [t.id, t] as const));
              const next = nextIdsInOrder.map((id) => {
                const task = byId.get(id);
                if (!task) return null;
                if (id !== event.taskId) return task;
                return {
                  ...task,
                  status: statusOption,
                };
              });

              const remaining = prev.filter((t) => !nextIdsInOrder.includes(t.id));
              return [...next.filter((t): t is Types.Task => Boolean(t)), ...remaining];
            });
          }}
        />
      </div>
    );
  },
};

export const Archived: Story = {
  ...Default,
  args: { canEdit: true, board: { name: "Past launches", archivedAt: "2026-11-01T00:00:00Z" } },
};
