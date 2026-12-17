import React, { useState } from "react";
import type { Meta, StoryObj } from "@storybook/react-vite";
import { KanbanBoard } from "..";
import type { KanbanStatus, KanbanState } from "../KanbanView/types";
import * as Types from "../types";
import {
  mockMilestones,
  mockPeople,
  mockTasks,
  PENDING_STATUS,
  IN_PROGRESS_STATUS,
  DONE_STATUS,
  CANCELED_STATUS,
} from "../tests/mockData";
import { usePersonFieldSearch } from "../../utils/storybook/usePersonFieldSearch";
import type { ColumnColorMode } from "../columnColors";
import { createMockRichTextHandlers } from "../../utils/storybook/richEditor";
import { defaultFormattedTimePreferences } from "../../utils/storybook/formattedTime";

type Story = StoryObj<typeof meta>;

const meta: Meta<typeof KanbanBoard> = {
  title: "Components/TaskBoard/Kanban",
  component: KanbanBoard,
  parameters: {
    layout: "fullscreen",
  },
  decorators: [
    (StoryComponent) => (
      <div className="min-h-[800px] py-[4.5rem] px-2 bg-surface-base">
        <StoryComponent />
      </div>
    ),
  ],
};

export default meta;

const BASE_STATUSES: Types.Status[] = [PENDING_STATUS, IN_PROGRESS_STATUS, DONE_STATUS, CANCELED_STATUS];
const SIX_STATUSES: Types.Status[] = [
  { id: "pending", value: "pending", label: "Pending", color: "gray", icon: "circleDashed", index: 0 },
  { id: "in_progress", value: "in_progress", label: "In progress", color: "blue", icon: "circleDot", index: 1 },
  { id: "review", value: "review", label: "Review", color: "gray", icon: "circleDot", index: 2 },
  { id: "qa", value: "qa", label: "QA", color: "blue", displayColor: "purple", icon: "circleDot", index: 3 },
  { id: "done", value: "done", label: "Done", color: "green", icon: "circleCheck", index: 4, closed: true },
  { id: "canceled", value: "canceled", label: "Canceled", color: "red", icon: "circleX", index: 5, closed: true },
];
const WIDE_STATUSES: Types.Status[] = [
  { id: "backlog", value: "backlog", label: "Backlog", color: "gray", icon: "circleDashed", index: 0 },
  { id: "ready", value: "ready", label: "Ready", color: "blue", icon: "circleDot", index: 1 },
  { id: "blocked", value: "blocked", label: "Blocked", color: "red", icon: "circleX", index: 2 },
  { id: "pending", value: "pending", label: "Pending", color: "gray", icon: "circleDashed", index: 3 },
  { id: "in_progress", value: "in_progress", label: "In progress", color: "blue", icon: "circleDot", index: 4 },
  { id: "review", value: "review", label: "Review", color: "gray", icon: "circleDot", index: 5 },
  { id: "qa", value: "qa", label: "QA", color: "blue", icon: "circleDot", index: 6 },
  { id: "done", value: "done", label: "Done", color: "green", icon: "circleCheck", index: 7, closed: true },
  { id: "canceled", value: "canceled", label: "Canceled", color: "red", icon: "circleX", index: 8, closed: true },
];

const emptyKanbanState = (statuses: Types.Status[]): KanbanState =>
  statuses.reduce<KanbanState>((acc, status) => {
    acc[status.value] = [];
    return acc;
  }, {});

const toKanbanStatus = (task: Types.Task, statuses: Types.Status[]): KanbanStatus => {
  const value = task.status?.value || task.status?.id;
  const match = statuses.find((status) => status.value === value);
  return match?.value ?? statuses[0]?.value ?? "unassigned";
};

const buildKanbanStateFromTasks = (tasks: Types.Task[], statuses: Types.Status[]) => {
  const state = emptyKanbanState(statuses);
  tasks.forEach((task) => {
    const status = toKanbanStatus(task, statuses);
    state[status]?.push(task.id);
  });

  return state;
};

const spreadTasksAcrossStatuses = (tasks: Types.Task[], statuses: Types.Status[]): Types.Task[] => {
  if (statuses.length === 0) return tasks;

  return tasks.map((task, index) => {
    const status = statuses[index % statuses.length] ?? task.status ?? null;

    return {
      ...task,
      status,
    };
  });
};

const updateTasksAfterMove = (
  tasks: Types.Task[],
  taskId: string,
  status: KanbanStatus,
  statuses: Types.Status[],
): Types.Task[] => {
  return tasks.map((task) => {
    if (task.id !== taskId) return task;
    const statusOption =
      statuses.find((s) => s.value === status) ||
      ({
        id: status,
        value: status,
        label: status,
        color: "gray",
        icon: "circleDot",
        index: statuses.length,
      } as Types.Status);

    return {
      ...task,
      status: {
        ...(task.status || {}),
        ...statusOption,
      },
    };
  });
};

const filterTasksByMilestone = (tasks: Types.Task[], milestone: Types.Milestone | null) =>
  tasks.filter((task) => !task._isHelperTask && (milestone ? task.milestone?.id === milestone.id : !task.milestone));

export const BasicKanban: Story = {
  name: "Working board",
  parameters: {
    docs: {
      description: {
        story: "Shows the stronger card hierarchy, column counts, and persistent board actions with active work.",
      },
    },
  },
  render: () => {
    const milestone = mockMilestones.q2Release;
    if (!milestone) return <div>Missing mock milestone data</div>;

    const initialTasks = filterTasksByMilestone(mockTasks("project"), milestone);
    const [tasks, setTasks] = useState<Types.Task[]>(initialTasks);
    const [kanbanState, setKanbanState] = useState<KanbanState>(buildKanbanStateFromTasks(initialTasks, BASE_STATUSES));
    const assigneeSearch = usePersonFieldSearch(Object.values(mockPeople));

    return (
      <KanbanBoard
        milestone={milestone}
        tasks={tasks}
        statuses={BASE_STATUSES}
        kanbanState={kanbanState}
        getTaskPageProps={(_taskId, _ctx) => null}
        assigneePersonSearch={assigneeSearch}
        canEdit
        onTaskCreate={(payload) => {
          const newTask: Types.Task = {
            id: `task-${Date.now()}`,
            title: payload.title,
            status: payload.status || null,
            description: null,
            link: "#",
            assignees: [],
            milestone: payload.milestone,
            dueDate: payload.dueDate,
            hasDescription: false,
            hasComments: false,
            commentCount: 0,
            type: "project",
          };
          setTasks((prev) => [...prev, newTask]);
          setKanbanState((prev) => {
            const statusValue = payload.status?.value || BASE_STATUSES[0]?.value || "pending";
            return {
              ...prev,
              [statusValue]: [...(prev[statusValue] || []), newTask.id],
            };
          });
        }}
        onTaskAssigneeChange={(taskId, assignees) =>
          setTasks((prev) => prev.map((task) => (task.id === taskId ? { ...task, assignees } : task)))
        }
        onTaskDueDateChange={(taskId, dueDate) =>
          setTasks((prev) => prev.map((task) => (task.id === taskId ? { ...task, dueDate } : task)))
        }
        onTaskKanbanChange={(event) => {
          setKanbanState(event.updatedKanbanState);
          setTasks((prev) => updateTasksAfterMove(prev, event.taskId, event.to.status, BASE_STATUSES));
        }}
      />
    );
  },
};

function columnColorStory(initialMode: ColumnColorMode): Story {
  return {
    ...BasicKanban,
    name: `${initialMode[0]?.toUpperCase()}${initialMode.slice(1)} column colors`,
    beforeEach: () => {
      const previousMode = window.localStorage.getItem("board:columnColors");
      window.localStorage.setItem("board:columnColors", initialMode);
      return () => {
        if (previousMode === null) window.localStorage.removeItem("board:columnColors");
        else window.localStorage.setItem("board:columnColors", previousMode);
      };
    },
  };
}

export const VividColumnColors = columnColorStory("vivid");
export const SoftColumnColors = columnColorStory("soft");
export const BorderedColumnColors = columnColorStory("bordered");
export const NoColumnColors = columnColorStory("none");

export const SixStatusBoard: Story = {
  render: () => {
    const milestone = mockMilestones.productLaunch;
    if (!milestone) return <div>Missing mock milestone data</div>;

    const seededTasks = spreadTasksAcrossStatuses(
      filterTasksByMilestone(mockTasks("project"), milestone),
      SIX_STATUSES,
    );
    const [tasks, setTasks] = useState<Types.Task[]>(seededTasks);
    const [kanbanState, setKanbanState] = useState<KanbanState>(buildKanbanStateFromTasks(seededTasks, SIX_STATUSES));
    const assigneeSearch = usePersonFieldSearch(Object.values(mockPeople));

    return (
      <KanbanBoard
        milestone={milestone}
        tasks={tasks}
        statuses={SIX_STATUSES}
        kanbanState={kanbanState}
        getTaskPageProps={(_taskId, _ctx) => null}
        assigneePersonSearch={assigneeSearch}
        canEdit
        onTaskCreate={(payload) => {
          const newTask: Types.Task = {
            id: `task-${Date.now()}`,
            title: payload.title,
            status: payload.status || null,
            description: null,
            link: "#",
            assignees: [],
            milestone: payload.milestone,
            dueDate: payload.dueDate,
            hasDescription: false,
            hasComments: false,
            commentCount: 0,
            type: "project",
          };
          setTasks((prev) => [...prev, newTask]);
          setKanbanState((prev) => {
            const statusValue = payload.status?.value || SIX_STATUSES[0]?.value || "pending";
            return {
              ...prev,
              [statusValue]: [...(prev[statusValue] || []), newTask.id],
            };
          });
        }}
        onTaskAssigneeChange={(taskId, assignees) =>
          setTasks((prev) => prev.map((task) => (task.id === taskId ? { ...task, assignees } : task)))
        }
        onTaskDueDateChange={(taskId, dueDate) =>
          setTasks((prev) => prev.map((task) => (task.id === taskId ? { ...task, dueDate } : task)))
        }
        onTaskKanbanChange={(event) => {
          setKanbanState(event.updatedKanbanState);
          setTasks((prev) => updateTasksAfterMove(prev, event.taskId, event.to.status, SIX_STATUSES));
        }}
      />
    );
  },
};

export const AutoScrollEdgeColumns: Story = {
  render: () => {
    const milestone = mockMilestones.q2Release;
    if (!milestone) return <div>Missing mock milestone data</div>;

    const wideTasks = spreadTasksAcrossStatuses(filterTasksByMilestone(mockTasks("project"), milestone), WIDE_STATUSES);
    const [tasks, setTasks] = useState<Types.Task[]>(wideTasks);
    const [kanbanState, setKanbanState] = useState<KanbanState>(buildKanbanStateFromTasks(wideTasks, WIDE_STATUSES));
    const assigneeSearch = usePersonFieldSearch(Object.values(mockPeople));

    return (
      <KanbanBoard
        milestone={milestone}
        tasks={tasks}
        statuses={WIDE_STATUSES}
        kanbanState={kanbanState}
        getTaskPageProps={(_taskId, _ctx) => null}
        assigneePersonSearch={assigneeSearch}
        canEdit
        onTaskCreate={(payload) => {
          const newTask: Types.Task = {
            id: `task-${Date.now()}`,
            title: payload.title,
            status: payload.status || null,
            description: null,
            link: "#",
            assignees: [],
            milestone: payload.milestone,
            dueDate: payload.dueDate,
            hasDescription: false,
            hasComments: false,
            commentCount: 0,
            type: "project",
          };
          setTasks((prev) => [...prev, newTask]);
          setKanbanState((prev) => {
            const statusValue = payload.status?.value || WIDE_STATUSES[0]?.value || "pending";
            return {
              ...prev,
              [statusValue]: [...(prev[statusValue] || []), newTask.id],
            };
          });
        }}
        onTaskAssigneeChange={(taskId, assignees) =>
          setTasks((prev) => prev.map((task) => (task.id === taskId ? { ...task, assignees } : task)))
        }
        onTaskDueDateChange={(taskId, dueDate) =>
          setTasks((prev) => prev.map((task) => (task.id === taskId ? { ...task, dueDate } : task)))
        }
        onTaskKanbanChange={(event) => {
          setKanbanState(event.updatedKanbanState);
          setTasks((prev) => updateTasksAfterMove(prev, event.taskId, event.to.status, WIDE_STATUSES));
        }}
      />
    );
  },
};

export const EmptyStates: Story = {
  name: "Empty board",
  parameters: {
    docs: {
      description: {
        story: "Shows the inline Add task action and collapsed closed statuses used when a board has no work yet.",
      },
    },
  },
  render: () => {
    const milestone = mockMilestones.emptyMilestone;
    if (!milestone) return <div>Missing mock milestone data</div>;

    const [tasks, setTasks] = useState<Types.Task[]>([]);
    const [kanbanState, setKanbanState] = useState<KanbanState>(emptyKanbanState(BASE_STATUSES));
    const assigneeSearch = usePersonFieldSearch(Object.values(mockPeople));

    return (
      <KanbanBoard
        milestone={milestone}
        tasks={tasks}
        statuses={BASE_STATUSES}
        kanbanState={kanbanState}
        getTaskPageProps={(_taskId, _ctx) => null}
        assigneePersonSearch={assigneeSearch}
        canEdit
        onTaskCreate={(payload) => {
          const newTask: Types.Task = {
            id: `task-${Date.now()}`,
            title: payload.title,
            status: payload.status || null,
            description: null,
            link: "#",
            assignees: [],
            milestone: payload.milestone,
            dueDate: payload.dueDate,
            hasDescription: false,
            hasComments: false,
            commentCount: 0,
            type: "project",
          };
          setTasks((prev) => [...prev, newTask]);
          setKanbanState((prev) => {
            const statusValue = payload.status?.value || BASE_STATUSES[0]?.value || "pending";
            return {
              ...prev,
              [statusValue]: [...(prev[statusValue] || []), newTask.id],
            };
          });
        }}
        onTaskAssigneeChange={(taskId, assignees) =>
          setTasks((prev) => prev.map((task) => (task.id === taskId ? { ...task, assignees } : task)))
        }
        onTaskDueDateChange={(taskId, dueDate) =>
          setTasks((prev) => prev.map((task) => (task.id === taskId ? { ...task, dueDate } : task)))
        }
      />
    );
  },
};

export const WithStatusManagement: Story = {
  render: () => {
    const milestone = mockMilestones.q2Release;
    if (!milestone) return <div>Missing mock milestone data</div>;

    const initialTasks = filterTasksByMilestone(mockTasks("project"), milestone);
    const [statuses, setStatuses] = useState<Types.Status[]>(BASE_STATUSES);
    const [tasks, setTasks] = useState<Types.Task[]>(initialTasks);
    const [kanbanState, setKanbanState] = useState<KanbanState>(buildKanbanStateFromTasks(initialTasks, statuses));
    const assigneeSearch = usePersonFieldSearch(Object.values(mockPeople));

    return (
      <KanbanBoard
        milestone={milestone}
        tasks={tasks}
        statuses={statuses}
        kanbanState={kanbanState}
        getTaskPageProps={(_taskId, _ctx) => null}
        assigneePersonSearch={assigneeSearch}
        canEdit
        onStatusesChange={(data) => {
          const nextStatuses = data.nextStatuses;
          setStatuses(nextStatuses);
          setKanbanState((prev) => {
            const base = emptyKanbanState(nextStatuses);
            (Object.keys(base) as KanbanStatus[]).forEach((status) => {
              if (prev[status]) {
                base[status] = prev[status] ?? [];
              }
            });
            return base;
          });
        }}
        onTaskCreate={(payload) => {
          const newTask: Types.Task = {
            id: `task-${Date.now()}`,
            title: payload.title,
            status: payload.status || null,
            description: null,
            link: "#",
            assignees: [],
            milestone: payload.milestone,
            dueDate: payload.dueDate,
            hasDescription: false,
            hasComments: false,
            commentCount: 0,
            type: "project",
          };
          setTasks((prev) => [...prev, newTask]);
          setKanbanState((prev) => {
            const statusValue = payload.status?.value || statuses[0]?.value || "pending";
            return {
              ...prev,
              [statusValue]: [...(prev[statusValue] || []), newTask.id],
            };
          });
        }}
        onTaskAssigneeChange={(taskId, assignees) =>
          setTasks((prev) => prev.map((task) => (task.id === taskId ? { ...task, assignees } : task)))
        }
        onTaskDueDateChange={(taskId, dueDate) =>
          setTasks((prev) => prev.map((task) => (task.id === taskId ? { ...task, dueDate } : task)))
        }
        onTaskKanbanChange={(event) => {
          setKanbanState(event.updatedKanbanState);
          setTasks((prev) => updateTasksAfterMove(prev, event.taskId, event.to.status, statuses));
        }}
      />
    );
  },
};

export const Archiving: Story = {
  render: () => {
    const initialTasks = spreadTasksAcrossStatuses(mockTasks("project"), BASE_STATUSES).map((task, index) => ({
      ...task,
      archivedAt: task.status?.closed && index % 2 === 0 ? new Date("2026-10-01T12:00:00Z") : null,
    }));
    const [tasks, setTasks] = useState<Types.Task[]>(initialTasks);
    return (
      <KanbanBoard
        tasks={tasks}
        statuses={BASE_STATUSES}
        kanbanState={buildKanbanStateFromTasks(tasks, BASE_STATUSES)}
        canEdit
        getTaskPageProps={(taskId) => {
          const task = tasks.find((task) => task.id === taskId);
          if (!task) return null;
          return {
            variant: "project-task",
            name: task.title,
            onNameChange: async () => true,
            description: null,
            onDescriptionChange: async () => true,
            status: task.status,
            statusOptions: BASE_STATUSES,
            onStatusChange: () => undefined,
            dueDate: task.dueDate ?? undefined,
            onDueDateChange: () => undefined,
            reminders: [],
            onRemindersChange: async () => true,
            assignees: task.assignees ?? [],
            onAssigneesChange: () => undefined,
            milestone: null,
            milestones: [],
            onMilestoneChange: () => undefined,
            onMilestoneSearch: async () => undefined,
            createdAt: new Date("2026-10-01T12:00:00Z"),
            createdBy: null,
            subscriptions: { hidden: true, isSubscribed: false, onToggle: () => undefined, entityType: "project_task" },
            onDelete: async () => undefined,
            assigneePersonSearch: { people: [], onSearch: async () => undefined },
            richTextHandlers: createMockRichTextHandlers(),
            canEdit: true,
            onAddComment: () => undefined,
            onEditComment: () => undefined,
            onDeleteComment: () => undefined,
            formattedTimePreferences: defaultFormattedTimePreferences,
          };
        }}
        onTaskArchiveChange={async (taskId, archived) => {
          setTasks((tasks) =>
            tasks.map((task) => (task.id === taskId ? { ...task, archivedAt: archived ? new Date() : null } : task)),
          );
          return true;
        }}
      />
    );
  },
};
