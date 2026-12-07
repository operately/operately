import type { Meta, StoryObj } from "@storybook/react-vite";
import React from "react";
import { useSearchParams } from "react-router";
import { TaskSlideIn } from "../TaskBoard/KanbanView/TaskSlideIn";
import type { Task } from "../TaskBoard/types";
import { useMockTaskBoardActions } from "../utils/storybook/tasks";
import { useMockSubscriptions } from "../utils/storybook/subscriptions";
import { usePersonFieldSearch } from "../utils/storybook/usePersonFieldSearch";

import { ProfilePage } from "./index";

import { PersonCard } from "../PersonCard";
import { WorkMap } from "../WorkMap";
import { genPeople } from "../utils/storybook/genPeople";
import { mockItems, mockTasksTabItems, mockTaskStatusOptions } from "../WorkMap/tests/mockData";
import { createMockRichEditorHandlers, createMockRichTextHandlers } from "../utils/storybook/richEditor";
import { defaultFormattedTimePreferences } from "../utils/storybook/formattedTime";
import { asRichText } from "../utils/storybook/richContent";

const meta = {
  title: "Pages/ProfilePage",
  component: ProfilePage,
  parameters: {
    layout: "fullscreen",
    reactRouter: {
      path: "/profile?tab=tasks",
      routePath: "/profile",
    },
  },
} satisfies Meta<typeof ProfilePage>;

export default meta;
type Story = StoryObj<typeof meta>;

function toProfilePerson(person: {
  id: string;
  fullName: string;
  title: string;
  avatarUrl: string | null;
  profileLink: string;
}): PersonCard.Person {
  const email = `${person.id}@example.com`;

  return {
    id: person.id,
    fullName: person.fullName,
    email,
    avatarUrl: person.avatarUrl,
    title: person.title,
    profileLink: person.profileLink,
  };
}

const [person, manager, peer1, peer2, report1, report2, viewer] = genPeople(7).map(toProfilePerson);

const defaultWorkMap: WorkMap.Item[] = [...mockItems, ...mockTasksTabItems];
const defaultReviewerWorkMap: WorkMap.Item[] = mockItems.slice(0, 2);

const defaultArgs: ProfilePage.Props = {
  taskList: { canEdit: false },
  title: "Profile",

  person: person!,
  manager: manager!,
  peers: [peer1!, peer2!],
  reports: [report1!, report2!],

  workMap: defaultWorkMap,
  reviewerWorkMap: defaultReviewerWorkMap,
  taskOrdering: [],
  onTaskOrderingChange: async () => {},
  taskOrderingSaving: false,

  activityFeed: (
    <div className="bg-surface-base border border-surface-outline rounded-lg p-4">Activity feed placeholder</div>
  ),

  editProfilePath: "#",
  canEditProfile: true,

  viewer: viewer!,

  aboutMe: asRichText("Coffee nerd, jazz fan, and always happy to share shortcuts."),
  mentionedPersonLookup: createMockRichEditorHandlers().mentionedPersonLookup,
  formattedTimePreferences: defaultFormattedTimePreferences,
};

export const Default: Story = {
  args: defaultArgs,
};

export const ReorderTasks: Story = {
  args: { ...defaultArgs, viewer: defaultArgs.person },
  render: function ReorderTasksStory(args) {
    const [taskOrdering, setTaskOrdering] = React.useState<string[]>([]);
    return (
      <ProfilePage {...args} taskOrdering={taskOrdering} onTaskOrderingChange={async (ids) => setTaskOrdering(ids)} />
    );
  },
};

export const ChangeTaskStatus: Story = {
  args: { ...defaultArgs, viewer: defaultArgs.person },
  parameters: { reactRouter: { routePath: "*" } },
  render: function ChangeTaskStatusStory(args) {
    const [params] = useSearchParams();
    const [ordering, setOrdering] = React.useState<string[]>([]);
    const [tasks, setTasks] = React.useState<Task[]>(() =>
      mockTasksTabItems
        .filter((item) => !item.taskStatus?.closed)
        .map((item) => ({
          id: item.id,
          title: item.name,
          status: item.taskStatus,
          description: null,
          milestone: null,
          type: item.project ? "project" : "space",
          dueDate: item.timeframe?.endDate ?? null,
          link: `?tab=tasks&taskId=${item.id}`,
          assignees: [args.person],
        })),
    );
    const selected = mockTasksTabItems.find((task) => task.id === params.get("taskId"));
    const subscriptions = useMockSubscriptions({ entityType: selected?.project ? "project_task" : "space_task" });
    const statuses = [...mockTaskStatusOptions];
    const actions = useMockTaskBoardActions({ tasks, setTasks, statuses, subscriptions });
    const assigneePersonSearch = usePersonFieldSearch([args.person]);
    const details =
      selected &&
      actions.getTaskPageProps(selected.id, {
        ...actions,
        tasks,
        statuses,
        assigneePersonSearch,
        richTextHandlers: createMockRichTextHandlers(),
      });

    const workMap = args.workMap.flatMap((item) => {
      if (item.type !== "task") return [item];
      const task = tasks.find((task) => task.id === item.id);
      if (!task || task.status?.closed) return [];
      return [
        {
          ...item,
          name: task.title,
          projectPath: item.project ? "/?path=/story/pages-projectpage--default" : null,
          spacePath: "/?path=/story/pages-workmapspacepage--default",
          taskStatus: task.status,
          taskStatuses: statuses,
          itemPath: task.link,
          timeframe: { startDate: item.timeframe?.startDate ?? null, endDate: task.dueDate },
          canEditTask: true,
        },
      ];
    });
    return (
      <ProfilePage
        {...args}
        workMap={workMap}
        taskOrdering={ordering}
        onTaskOrderingChange={async (ids) => setOrdering(ids)}
        onTaskStatusChange={async (item, status) => actions.onTaskStatusChange(item.id, status)}
        renderTaskSlideIn={(_, close, parent) =>
          details && (
            <TaskSlideIn
              isOpen
              onClose={close}
              taskPageProps={{ ...details, parent, variant: selected?.project ? "project-task" : "space-task" }}
            />
          )
        }
      />
    );
  },
};

export const ProjectTaskSlideIn: Story = {
  ...ChangeTaskStatus,
  parameters: { reactRouter: { path: "/profile?tab=tasks&taskId=task-1", routePath: "*" } },
};

export const SpaceTaskSlideIn: Story = {
  ...ChangeTaskStatus,
  parameters: { reactRouter: { path: "/profile?tab=tasks&taskId=task-team-offsite", routePath: "*" } },
};

export const TaskOrderingSaveFailure: Story = {
  args: {
    ...defaultArgs,
    viewer: defaultArgs.person,
    onTaskOrderingChange: async () => {
      throw new Error("Offline");
    },
  },
};

export const EmptyTasks: Story = {
  args: {
    ...defaultArgs,
    workMap: mockItems,
  },
};
