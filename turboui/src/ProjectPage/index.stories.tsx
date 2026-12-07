import type { Meta, StoryObj } from "@storybook/react-vite";
import { expect, userEvent, within } from "storybook/test";
import React, { useState } from "react";

import { DateField } from "../DateField";
import { PrivacyField } from "../PrivacyField";
import { createContextualDate } from "../DateField/mockData";
import { DONE_STATUS, PENDING_STATUS, mockEmptyTasks, mockMilestones, mockTasks } from "../TaskBoard/tests/mockData";
import * as TaskBoardTypes from "../TaskBoard/types";
import { genPeople } from "../utils/storybook/genPeople";
import { useMockMilestoneOrdering } from "../utils/storybook/milestones";
import { createMockRichTextHandlers } from "../utils/storybook/richEditor";
import { defaultFormattedTimePreferences } from "../utils/storybook/formattedTime";
import { asRichText, asRichTextWithList } from "../utils/storybook/richContent";
import { spaceSearchFn } from "../utils/storybook/spaceSearchFn";
import { useMockTaskBoardActions } from "../utils/storybook/tasks";
import { ProjectPage } from "./index";
import {
  ProjectPageWithDocsAndFilesStory,
  type ProjectPageWithDocsAndFilesStoryData,
} from "./ProjectPageWithDocsAndFilesStory";
import { useMockSubscriptions } from "../utils/storybook/subscriptions";
import { usePersonFieldSearch } from "../utils/storybook/usePersonFieldSearch";
import { assertPresent } from "../utils/assertions";
import { generatePermissions } from "../utils/storybook/permissions";

const DEFAULT_STATUSES: TaskBoardTypes.Status[] = [
  { id: "pending", value: "pending", label: "Not started", color: "gray", icon: "circleDashed", index: 0 },
  { id: "progress", value: "in_progress", label: "In progress", color: "blue", icon: "circleDot", index: 1 },
  { id: "qa", value: "qa", label: "QA", color: "blue", icon: "circleDot", index: 2 },
  { id: "done", value: "done", label: "Done", color: "green", icon: "circleCheck", index: 3 },
  { id: "canceled", value: "canceled", label: "Canceled", color: "red", icon: "circleX", index: 4 },
];

const defaultProjectAccessLevels: PrivacyField.AccessLevels = {
  company: "view",
  space: "view",
};

// Date helpers for dynamic, credible timelines
function addDays(date: Date, days: number): Date {
  const d = new Date(date);
  d.setDate(d.getDate() + days);
  return d;
}

function daysAgo(days: number): Date {
  return addDays(new Date(), -days);
}

const people = genPeople(5);
const currentViewer = people[0]!;

const meta: Meta<typeof ProjectPage> = {
  title: "Pages/ProjectPage",
  component: ProjectPage,
  parameters: {
    layout: "fullscreen",
  },
};

export default meta;
type Story = Omit<StoryObj<typeof meta>, "args"> & {
  args?: StoryObj<typeof meta>["args"];
};

// Mock people data for search
const mockPeople: TaskBoardTypes.Person[] = [
  { id: "user-1", fullName: "Alice Johnson", avatarUrl: "https://i.pravatar.cc/150?u=alice" },
  { id: "user-2", fullName: "Bob Smith", avatarUrl: "https://i.pravatar.cc/150?u=bob" },
  { id: "user-3", fullName: "Charlie Brown", avatarUrl: "https://i.pravatar.cc/150?u=charlie" },
  { id: "user-4", fullName: "Diana Prince", avatarUrl: null },
];

// Mock contributors data for project sidebar
const mockContributors: ProjectPage.Contributor[] = [
  {
    id: "contrib-1",
    person: {
      id: "1",
      fullName: "Alice Johnson",
      avatarUrl: "https://i.pravatar.cc/150?u=alice",
      profileLink: "/people/alice",
      title: "Frontend Development & UI/UX",
    },
    responsibility: "Frontend Development & UI/UX",
    accessLevel: 70,
  },
  {
    id: "contrib-2",
    person: {
      id: "2",
      fullName: "Bob Smith",
      avatarUrl: "https://i.pravatar.cc/150?u=bob",
      profileLink: "/people/bob",
      title: "Backend Architecture & API Design",
    },
    responsibility: "Backend Architecture & API Design",
    accessLevel: 70,
  },
  {
    id: "contrib-3",
    person: {
      id: "3",
      fullName: "Charlie Brown",
      avatarUrl: "https://i.pravatar.cc/150?u=charlie",
      profileLink: "/people/charlie",
      title: "Quality Assurance & Testing",
    },
    responsibility: "Quality Assurance & Testing",
    accessLevel: 40,
  },
];

const defaultSpace: ProjectPage.Space = {
  id: "1",
  name: "Product",
  link: "#",
};

// Mock parent goal search
const mockParentGoalSearch = async ({ query }: { query: string }): Promise<ProjectPage.ParentGoal[]> => {
  const goals = [
    { id: "1", name: "Improve Customer Experience", link: "/goals/1" },
    { id: "2", name: "Increase Product Adoption", link: "/goals/2" },
    { id: "3", name: "Expand Market Reach", link: "/goals/3" },
  ];
  return goals.filter((goal) => goal.name.toLowerCase().includes(query.toLowerCase()));
};

// Mock check-ins data (weekly cadence; last within 6 days)
const mockCheckIns: ProjectPage.CheckIn[] = [
  {
    id: "checkin-1",
    author: people[4]!,
    date: daysAgo(2),
    content: asRichText(
      "Project kickoff complete and scope confirmed. Team aligned on goals and short, iterative milestones. Initial prototypes are validated with 5 users; no blockers.",
    ),
    link: "/projects/1/check-ins/1",
    commentCount: 5,
    status: "on_track",
  },
  {
    id: "checkin-2",
    author: people[1]!,
    date: daysAgo(9),
    content: asRichText(
      "First sprint wrapped. Navigation and auth flows landed; minor delays on analytics due to vendor API changes. Risk mitigated by simplifying scope.",
    ),
    link: "/projects/1/check-ins/2",
    commentCount: 2,
    status: "caution",
  },
  {
    id: "checkin-3",
    author: people[2]!,
    date: daysAgo(16),
    content: asRichText(
      "Environment ready and baseline design tokens shipped. Team has access to repos and CI. Kicked off weekly usability sessions.",
    ),
    link: "/projects/1/check-ins/3",
    commentCount: 8,
    status: "on_track",
  },
];

const mockOverdueCheckIns: ProjectPage.CheckIn[] = [
  {
    id: "checkin-overdue-1",
    author: people[4]!,
    date: daysAgo(10),
    content: asRichText(
      "Referral tracking is live in staging, but we still need to resolve attribution reporting before the next rollout milestone.",
    ),
    link: "/projects/1/check-ins/overdue-1",
    commentCount: 3,
    status: "caution",
  },
  {
    id: "checkin-overdue-2",
    author: people[1]!,
    date: daysAgo(17),
    content: asRichText(
      "Program mechanics are approved. Engineering started implementation and marketing is preparing the partner announcement.",
    ),
    link: "/projects/1/check-ins/overdue-2",
    commentCount: 4,
    status: "on_track",
  },
];

const mockDiscussions: ProjectPage.Discussion[] = [
  {
    id: "discussion-1",
    title: "Design Mockups",
    author: people[4]!,
    date: new Date(2025, 3, 17), // Apr 17th, 2025
    link: "/projects/1/discussions/1",
    content: asRichText(
      "Design mockups for the new authentication module. The team is working on the UI wireframes and backend architecture is being finalized.",
    ),
    commentCount: 5,
  },
  {
    id: "discussion-2",
    title: "Authentication Module",
    author: people[3]!,
    date: new Date(2025, 3, 10), // Apr 10th, 2025
    link: "/projects/1/discussions/2",
    content: asRichText(
      "Authentication module is ready for review. The team is working on the UI wireframes and backend architecture is being finalized.",
    ),
    commentCount: 2,
  },
  {
    id: "discussion-3",
    title: "Database Schema",
    author: people[2]!,
    date: new Date(2025, 3, 3), // Apr 3rd, 2025
    link: "/projects/1/discussions/3",
    content: asRichText(
      "Database schema finalized and development environment is set up. All team members have access to the repositories and development tools. Ready to start implementation phase next week.",
    ),
    commentCount: 8,
  },
];

const mobileAppDescription = asRichText(
  "Redesigning our mobile application to improve user experience and increase engagement. This project includes user research, wireframing, prototyping, and implementation.",
);

const aiAssistantDescription = asRichText(
  "This project introduces an intelligent assistant that participates in project discussions through comments. The AI will respond exclusively when team members mention it directly. It's designed to focus solely on discussion threads, without any interactions with project tasks or milestones.",
);

const workMapsRolloutDescription = asRichTextWithList(
  [
    "We're going towards turning the work maps on for everyone and removing legacy UI.",
    "Milestones (will add after bug is fixed):",
  ],
  [
    "No bugs / papercuts in current work maps",
    "My work",
    "Profile pages that show work maps in new layout",
    "New home section",
  ],
);

const docsAndFilesStoryData: ProjectPageWithDocsAndFilesStoryData = {
  currentViewer,
  defaultSpace,
  defaultStatuses: DEFAULT_STATUSES,
  mockCheckIns,
  mockContributors,
  mockDiscussions,
  mockPeople,
  parentGoalSearch: mockParentGoalSearch,
  people,
};

export const Default: Story = {
  render: ({ tasks: initialTasks, statuses: initialStatuses, ...args }) => {
    const championSearch = usePersonFieldSearch(people);
    const reviewerSearch = usePersonFieldSearch(people);
    const [tasks, setTasks] = useState(initialTasks ?? mockTasks("project"));
    // Use dynamic, short-horizon milestones to encourage manageable scopes
    const initialMilestones: TaskBoardTypes.Milestone[] = [
      {
        id: "m1",
        name: "Kickoff Complete",
        dueDate: createContextualDate(daysAgo(7), "day"),
        hasDescription: true,
        hasComments: true,
        commentCount: 2,
        status: "done",
        link: "#",
        kanbanLink: "#",
      },
      {
        id: "m2",
        name: "Usability Test Round 1",
        dueDate: createContextualDate(addDays(new Date(), 7), "day"),
        hasDescription: true,
        hasComments: false,
        status: "pending",
        link: "#",
        kanbanLink: "#",
      },
      {
        id: "m3",
        name: "Beta Release",
        dueDate: createContextualDate(addDays(new Date(), 21), "day"),
        hasDescription: false,
        hasComments: false,
        status: "pending",
        link: "#",
        kanbanLink: "#",
      },
    ];
    const { milestones, setMilestones, reorderMilestones } = useMockMilestoneOrdering({ initialMilestones });
    const [filters, setFilters] = useState<TaskBoardTypes.FilterCondition[]>([]);
    const [statuses, setStatuses] = useState<TaskBoardTypes.Status[]>(initialStatuses ?? DEFAULT_STATUSES);
    const [tasksView, setTasksView] = useState<TaskBoardTypes.TaskDisplayMode>("list");
    const [parentGoal, setParentGoal] = useState<ProjectPage.ParentGoal | null>({
      id: "1",
      name: "Improve Customer Experience",
      link: "/goals/1",
    });
    const [reviewer, setReviewer] = useState<ProjectPage.Person | null>(people[2] || null);
    const [startedAt, setStartedAt] = useState<DateField.ContextualDate | null>(() =>
      createContextualDate(daysAgo(7), "day"),
    );
    const [dueAt, setDueAt] = useState<DateField.ContextualDate | null>(() =>
      createContextualDate(addDays(new Date(), 21), "day"),
    );
    const [space, setSpace] = useState(defaultSpace);

    const handleMilestoneCreate = (newMilestoneData: ProjectPage.NewMilestonePayload) => {
      const milestoneId = `milestone-${Date.now()}-${Math.floor(Math.random() * 1000)}`;
      const newMilestone = { id: milestoneId, ...newMilestoneData };
      console.log("Milestone created:", newMilestone);

      // Add the new milestone to the milestones array
      setMilestones((prev) => [...prev, newMilestone]);

      return { success: true, milestone: newMilestone };
    };

    const handleMilestoneUpdate = (milestoneId: string, updates: TaskBoardTypes.UpdateMilestonePayload) => {
      console.log("Milestone updated:", milestoneId, updates);

      // Update the milestone in the milestones array
      const updatedMilestones = milestones.map((milestone) =>
        milestone.id === milestoneId ? { ...milestone, ...updates } : milestone,
      );
      setMilestones(updatedMilestones);

      const updatedTasks = tasks.map((task) => {
        if (task.milestone?.id === milestoneId) {
          return {
            ...task,
            milestone: { ...task.milestone, ...updates },
          };
        }
        return task;
      });
      setTasks(updatedTasks);
    };

    const subscriptions = useMockSubscriptions({ entityType: "project" });

    const taskActions = useMockTaskBoardActions({
      tasks,
      setTasks,
      statuses,
      subscriptions,
    });

    return (
      <ProjectPage
        workmapLink="#"
        closeLink="#"
        reopenLink="#"
        pauseLink="#"
        project={{ id: "project-1", name: "Mobile App Redesign" }}
        childrenCount={{
          tasksCount: tasks.length,
          discussionsCount: mockDiscussions.length,
          checkInsCount: mockCheckIns.length,
          docsAndFilesCount: 0,
        }}
        description={
          asRichText(
            "Our current mobile app has inconsistent navigation and dated UI patterns, lowering engagement and hurting task completion on key flows. Let's ship an incremental redesign that improves time-to-task, increases activation on first session, and raises weekly retention for target cohorts. Success is measured by +15% task completion on onboarding and +10% weekly active users for the beta cohort.",
          ) as any
        }
        space={space}
        setSpace={setSpace}
        spaceSearch={spaceSearchFn}
        champion={people[4] || null}
        setChampion={() => {}}
        reviewer={reviewer}
        setReviewer={setReviewer}
        status="on_track"
        state="active"
        closedAt={null}
        permissions={generatePermissions(true)}
        updateProjectName={async () => true}
        onDescriptionChange={async () => true}
        activityFeed={<div>Activity feed content</div>}
        tasks={tasks}
        kanbanState={taskActions.kanbanState}
        onTaskKanbanChange={taskActions.onTaskKanbanChange}
        milestones={milestones}
        searchableMilestones={milestones}
        onMilestoneSearch={async () => {}}
        assigneePersonSearch={usePersonFieldSearch(mockPeople)}
        onTaskCreate={taskActions.onTaskCreate}
        onTaskNameChange={taskActions.onTaskNameChange}
        onMilestoneCreate={handleMilestoneCreate}
        onTaskAssigneeChange={taskActions.onTaskAssigneeChange}
        onTaskDueDateChange={taskActions.onTaskDueDateChange}
        onTaskStatusChange={taskActions.onTaskStatusChange}
        onTaskDelete={taskActions.onTaskDelete}
        onTaskDescriptionChange={taskActions.onTaskDescriptionChange}
        getTaskPageProps={taskActions.getTaskPageProps}
        onMilestoneUpdate={handleMilestoneUpdate}
        onMilestoneComplete={async (id) => {
          setMilestones((current) =>
            current.map((milestone) => (milestone.id === id ? { ...milestone, status: "done" } : milestone)),
          );
        }}
        onMilestoneReorder={reorderMilestones}
        richTextHandlers={createMockRichTextHandlers()}
        formattedTimePreferences={defaultFormattedTimePreferences}
        filters={filters}
        onFiltersChange={setFilters}
        statuses={statuses}
        onSaveCustomStatuses={(data) => {
          console.log("Statuses updated:", data.nextStatuses);
          console.log("Deleted status replacements:", data.deletedStatusReplacements);
          setStatuses(data.nextStatuses);
        }}
        tasksView={tasksView}
        onTasksViewChange={setTasksView}
        parentGoal={parentGoal}
        setParentGoal={setParentGoal}
        parentGoalSearch={mockParentGoalSearch}
        startedAt={startedAt}
        setStartedAt={setStartedAt}
        dueAt={dueAt}
        setDueAt={setDueAt}
        contributors={mockContributors}
        accessLevels={defaultProjectAccessLevels}
        setAccessLevels={() => undefined}
        otherPeopleWithAccess={{ people: [], loading: false, onRequestLoad: () => undefined }}
        championSearch={championSearch}
        reviewerSearch={reviewerSearch}
        newCheckInLink="#"
        checkIns={mockCheckIns}
        newDiscussionLink="#"
        currentUser={currentViewer}
        discussions={mockDiscussions}
        onProjectDelete={() => {}}
        subscriptions={subscriptions}
        {...args}
      />
    );
  },
};

export const BoardView: Story = {
  parameters: {
    reactRouter: {
      path: "/projects/project-1?tab=tasks&taskDisplay=board",
      routePath: "/projects/:id",
    },
  },
  render: Default.render,
};

function firstWeekdayOfMonth(weekday: number): Date {
  const today = new Date();
  const first = new Date(today.getFullYear(), today.getMonth(), 1);
  first.setDate(1 + ((weekday - first.getDay() + 7) % 7));
  return first;
}

const firstFriday = firstWeekdayOfMonth(5);
const firstSunday = firstWeekdayOfMonth(0);

export const CalendarView: Story = {
  ...BoardView,
  args: {
    tasks: [
      ...mockTasks("project").map((task, index) => ({
        ...task,
        dueDate: index % 4 === 0 ? null : createContextualDate(addDays(new Date(), index - 3), "day"),
        assignees: people.slice(0, index % 4),
      })),
      ...mockTasks("project")
        .slice(0, 4)
        .map((task, index) => ({
          ...task,
          id: `mobile-calendar-${index}`,
          title:
            index === 3
              ? "A long weekend task title with anunbrokenidentifierthatmustwrapinsidethephoneagenda"
              : `Calendar agenda task ${index + 1}`,
          dueDate: createContextualDate(index === 3 ? firstSunday : firstFriday, "day"),
        })),
    ],
  },
  parameters: {
    reactRouter: { path: "/projects/project-1?tab=tasks&taskDisplay=calendar", routePath: "/projects/:id" },
  },
};

export const CrowdedCalendarView: Story = {
  ...CalendarView,
  args: {
    tasks: mockTasks("project")
      .slice(0, 12)
      .map((task) => ({
        ...task,
        dueDate: createContextualDate(firstSunday, "day"),
      })),
  },
};

const CUSTOM_CLOSED_STATUS: TaskBoardTypes.Status = {
  ...DONE_STATUS,
  id: "custom_closed",
  value: "custom_closed",
  label: "Custom closed",
};

const prioritizedCalendarScenarios: { title: string; status: TaskBoardTypes.Status | null; dayOffset: number }[] = [
  { title: "Alpha complete", status: CUSTOM_CLOSED_STATUS, dayOffset: 0 },
  { title: "Beta complete", status: DONE_STATUS, dayOffset: 0 },
  { title: "Zulu pending", status: null, dayOffset: 0 },
  { title: "Yankee pending", status: PENDING_STATUS, dayOffset: 0 },
  { title: "Complete", status: DONE_STATUS, dayOffset: 1 },
  { title: "Pending", status: PENDING_STATUS, dayOffset: 1 },
  { title: "Complete first", status: DONE_STATUS, dayOffset: 2 },
  { title: "Complete second", status: DONE_STATUS, dayOffset: 2 },
  { title: "Pending first", status: PENDING_STATUS, dayOffset: 3 },
  { title: "Pending second", status: null, dayOffset: 3 },
];

export const PrioritizedCalendarView: Story = {
  ...CrowdedCalendarView,
  args: {
    statuses: [PENDING_STATUS, DONE_STATUS, CUSTOM_CLOSED_STATUS],
    tasks: mockTasks("project")
      .slice(0, prioritizedCalendarScenarios.length)
      .map((task, index) => {
        const scenario = prioritizedCalendarScenarios[index];
        assertPresent(scenario, "Missing prioritized calendar scenario");
        return {
          ...task,
          id: `priority-${index}`,
          title: scenario.title,
          status: scenario.status,
          dueDate: createContextualDate(addDays(firstSunday, scenario.dayOffset), "day"),
        };
      }),
  },
};

export const OverdueCheckIn: Story = {
  render: () => {
    const championSearch = usePersonFieldSearch(people);
    const reviewerSearch = usePersonFieldSearch(people);
    const [tasks, setTasks] = useState([...mockTasks("project")]);
    const [milestones] = useState<TaskBoardTypes.Milestone[]>(Object.values(mockMilestones));
    const [filters, setFilters] = useState<TaskBoardTypes.FilterCondition[]>([]);
    const [statuses, setStatuses] = useState<TaskBoardTypes.Status[]>(DEFAULT_STATUSES);
    const [tasksView, setTasksView] = useState<TaskBoardTypes.TaskDisplayMode>("list");
    const [parentGoal, setParentGoal] = useState<ProjectPage.ParentGoal | null>({
      id: "2",
      name: "Increase Product Adoption",
      link: "/goals/2",
    });
    const [reviewer, setReviewer] = useState<ProjectPage.Person | null>(people[2] || null);
    const [startedAt, setStartedAt] = useState<DateField.ContextualDate | null>(() =>
      createContextualDate(daysAgo(28), "day"),
    );
    const [dueAt, setDueAt] = useState<DateField.ContextualDate | null>(() =>
      createContextualDate(addDays(new Date(), 14), "day"),
    );
    const [space, setSpace] = useState(defaultSpace);
    const subscriptions = useMockSubscriptions({ entityType: "project" });

    const taskActions = useMockTaskBoardActions({
      tasks,
      setTasks,
      statuses,
      subscriptions,
    });

    return (
      <ProjectPage
        workmapLink="#"
        closeLink="#"
        reopenLink="#"
        pauseLink="#"
        project={{ id: "project-overdue-check-in", name: "Launch customer referral program" }}
        childrenCount={{
          tasksCount: tasks.length,
          discussionsCount: mockDiscussions.length,
          checkInsCount: mockOverdueCheckIns.length,
          docsAndFilesCount: 0,
        }}
        description={
          asRichText(
            "Launch a referral program for active customers, covering referral tracking, rewards, lifecycle messaging, and reporting for the first campaign cohort.",
          ) as any
        }
        space={space}
        setSpace={setSpace}
        spaceSearch={spaceSearchFn}
        champion={people[4] || null}
        setChampion={() => {}}
        reviewer={reviewer}
        setReviewer={setReviewer}
        status="caution"
        state="active"
        nextCheckInScheduledAt={daysAgo(2)}
        closedAt={null}
        permissions={generatePermissions(true)}
        updateProjectName={async () => true}
        onDescriptionChange={async () => true}
        activityFeed={<div>Activity feed content</div>}
        tasks={tasks}
        kanbanState={taskActions.kanbanState}
        onTaskKanbanChange={taskActions.onTaskKanbanChange}
        milestones={milestones}
        searchableMilestones={milestones}
        onMilestoneSearch={async () => {}}
        assigneePersonSearch={usePersonFieldSearch(mockPeople)}
        onTaskCreate={taskActions.onTaskCreate}
        onTaskNameChange={taskActions.onTaskNameChange}
        onTaskAssigneeChange={taskActions.onTaskAssigneeChange}
        onTaskDueDateChange={taskActions.onTaskDueDateChange}
        onTaskStatusChange={taskActions.onTaskStatusChange}
        onTaskDelete={taskActions.onTaskDelete}
        onTaskDescriptionChange={taskActions.onTaskDescriptionChange}
        getTaskPageProps={taskActions.getTaskPageProps}
        onMilestoneCreate={() => {}}
        onMilestoneUpdate={() => {}}
        onMilestoneReorder={async () => {}}
        richTextHandlers={createMockRichTextHandlers()}
        formattedTimePreferences={defaultFormattedTimePreferences}
        filters={filters}
        onFiltersChange={setFilters}
        statuses={statuses}
        onSaveCustomStatuses={(data) => {
          setStatuses(data.nextStatuses);
        }}
        tasksView={tasksView}
        onTasksViewChange={setTasksView}
        parentGoal={parentGoal}
        setParentGoal={setParentGoal}
        parentGoalSearch={mockParentGoalSearch}
        startedAt={startedAt}
        setStartedAt={setStartedAt}
        dueAt={dueAt}
        setDueAt={setDueAt}
        contributors={mockContributors}
        accessLevels={defaultProjectAccessLevels}
        setAccessLevels={() => undefined}
        otherPeopleWithAccess={{ people: [], loading: false, onRequestLoad: () => undefined }}
        championSearch={championSearch}
        reviewerSearch={reviewerSearch}
        newCheckInLink="#"
        checkIns={mockOverdueCheckIns}
        newDiscussionLink="#"
        currentUser={currentViewer}
        discussions={mockDiscussions}
        onProjectDelete={() => {}}
        subscriptions={subscriptions}
      />
    );
  },
};

export const AddingMilestoneTask: Story = {
  render: OverdueCheckIn.render,
  parameters: {
    reactRouter: { path: "/projects/project-1?tab=tasks", routePath: "/projects/:id" },
  },
  play: async ({ canvasElement }) => {
    const canvas = within(canvasElement);
    const [addTask] = await canvas.findAllByRole("button", { name: "Add task" });
    assertPresent(addTask, "Expected an editable milestone");
    await userEvent.click(addTask);
    const input = canvas.getByRole("textbox", { name: "Add task" });
    await userEvent.type(input, "Prepare release notes");
    await expect(canvas.getByRole("button", { name: "Add" })).toBeEnabled();
  },
};

export const ReadOnly: Story = {
  render: () => {
    const championSearch = usePersonFieldSearch(people);
    const reviewerSearch = usePersonFieldSearch(people);
    const [tasks, setTasks] = useState([...mockTasks("project")]);
    const [milestones] = useState<TaskBoardTypes.Milestone[]>(Object.values(mockMilestones));
    const [reviewer, setReviewer] = useState<ProjectPage.Person | null>(people[1] || null); // Set reviewer for read-only story
    const startedAt = createContextualDate(new Date(2025, 1, 1), "day"); // February 1, 2025
    const dueAt = (() => {
      const oneMonthFromToday = new Date();
      oneMonthFromToday.setMonth(oneMonthFromToday.getMonth() + 1);
      return createContextualDate(oneMonthFromToday, "day");
    })();
    const [space, setSpace] = useState(defaultSpace);
    const subscriptions = useMockSubscriptions({ initial: false, entityType: "project" });

    const taskActions = useMockTaskBoardActions({
      tasks,
      setTasks,
      statuses: DEFAULT_STATUSES,
      subscriptions,
    });

    return (
      <ProjectPage
        workmapLink="#"
        closeLink="#"
        reopenLink="#"
        pauseLink="#"
        project={{ id: "project-1", name: "Mobile App Redesign" }}
        childrenCount={{
          tasksCount: mockTasks.length,
          discussionsCount: mockDiscussions.length,
          checkInsCount: mockCheckIns.length,
          docsAndFilesCount: 0,
        }}
        description={mobileAppDescription}
        space={space}
        setSpace={setSpace}
        spaceSearch={spaceSearchFn}
        champion={people[0] || null}
        setChampion={() => {}}
        reviewer={reviewer}
        setReviewer={setReviewer}
        status="on_track"
        state="active"
        closedAt={null}
        permissions={generatePermissions(false, {
          canView: true,
          canComment: true,
          canEdit: true,
        })}
        updateProjectName={async () => true}
        onDescriptionChange={async () => true}
        activityFeed={<div>Activity feed content</div>}
        tasks={tasks}
        kanbanState={taskActions.kanbanState}
        onTaskKanbanChange={taskActions.onTaskKanbanChange}
        milestones={milestones}
        searchableMilestones={milestones}
        onMilestoneSearch={async () => {}}
        assigneePersonSearch={usePersonFieldSearch(mockPeople)}
        onTaskStatusChange={taskActions.onTaskStatusChange}
        onTaskNameChange={taskActions.onTaskNameChange}
        onTaskCreate={taskActions.onTaskCreate}
        onMilestoneCreate={() => {}}
        onTaskAssigneeChange={taskActions.onTaskAssigneeChange}
        onTaskDueDateChange={taskActions.onTaskDueDateChange}
        onMilestoneUpdate={() => {}}
        onMilestoneReorder={async () => {}}
        onTaskDelete={taskActions.onTaskDelete}
        onTaskDescriptionChange={taskActions.onTaskDescriptionChange}
        getTaskPageProps={taskActions.getTaskPageProps}
        richTextHandlers={createMockRichTextHandlers()}
        formattedTimePreferences={defaultFormattedTimePreferences}
        filters={[]}
        onFiltersChange={() => {}}
        statuses={DEFAULT_STATUSES}
        onSaveCustomStatuses={() => {}}
        tasksView="list"
        onTasksViewChange={() => {}}
        parentGoal={{
          id: "2",
          name: "Increase Product Adoption",
          link: "/goals/2",
        }}
        setParentGoal={() => {}}
        parentGoalSearch={mockParentGoalSearch}
        startedAt={startedAt}
        setStartedAt={() => {}}
        dueAt={dueAt}
        setDueAt={() => {}}
        contributors={mockContributors}
        accessLevels={defaultProjectAccessLevels}
        setAccessLevels={() => undefined}
        otherPeopleWithAccess={{ people: [], loading: false, onRequestLoad: () => undefined }}
        championSearch={championSearch}
        reviewerSearch={reviewerSearch}
        newCheckInLink="#"
        checkIns={mockCheckIns}
        newDiscussionLink="#"
        currentUser={currentViewer}
        discussions={[]}
        onProjectDelete={() => {}}
        subscriptions={subscriptions}
      />
    );
  },
};

export const EmptyTasks: Story = {
  render: () => {
    const championSearch = usePersonFieldSearch(people);
    const reviewerSearch = usePersonFieldSearch(people);
    const [tasks, setTasks] = useState([...mockEmptyTasks]);
    const { milestones, setMilestones, reorderMilestones } = useMockMilestoneOrdering({ initialMilestones: [] });
    const [filters, setFilters] = useState<TaskBoardTypes.FilterCondition[]>([]);
    const [statuses, setStatuses] = useState<TaskBoardTypes.Status[]>(DEFAULT_STATUSES);
    const [tasksView, setTasksView] = useState<TaskBoardTypes.TaskDisplayMode>("list");
    const [reviewer, setReviewer] = useState<ProjectPage.Person | null>(people[3] || null);
    const [startedAt, setStartedAt] = useState<DateField.ContextualDate | null>(() => {
      const startDate = new Date(2025, 3, 1); // April 1, 2025
      return createContextualDate(startDate, "day");
    });
    const [dueAt, setDueAt] = useState<DateField.ContextualDate | null>(() => {
      const oneMonthFromToday = new Date();
      oneMonthFromToday.setMonth(oneMonthFromToday.getMonth() + 1);
      return createContextualDate(oneMonthFromToday, "day");
    });
    const [space, setSpace] = useState(defaultSpace);

    const handleMilestoneCreate = (newMilestoneData: ProjectPage.NewMilestonePayload) => {
      const milestoneId = `milestone-${Date.now()}-${Math.floor(Math.random() * 1000)}`;
      const newMilestone = { id: milestoneId, ...newMilestoneData };
      console.log("Milestone created:", newMilestone);

      // Add the new milestone to the milestones array
      setMilestones((prev) => [...prev, newMilestone]);
    };

    const subscriptions = useMockSubscriptions({ entityType: "project" });

    const taskActions = useMockTaskBoardActions({
      tasks,
      setTasks,
      statuses,
      subscriptions,
    });

    return (
      <ProjectPage
        workmapLink="#"
        closeLink="#"
        reopenLink="#"
        pauseLink="#"
        project={{ id: "project-1", name: "Mobile App Redesign" }}
        childrenCount={{
          tasksCount: tasks.length,
          discussionsCount: mockDiscussions.length,
          checkInsCount: mockCheckIns.length,
          docsAndFilesCount: 0,
        }}
        description={mobileAppDescription}
        space={space}
        setSpace={setSpace}
        spaceSearch={spaceSearchFn}
        champion={people[0] || null}
        setChampion={() => {}}
        reviewer={reviewer}
        setReviewer={setReviewer}
        status="on_track"
        state="active"
        closedAt={null}
        permissions={generatePermissions(true)}
        updateProjectName={async () => true}
        onDescriptionChange={async () => true}
        activityFeed={<div>Activity feed content</div>}
        tasks={tasks}
        kanbanState={taskActions.kanbanState}
        onTaskKanbanChange={taskActions.onTaskKanbanChange}
        milestones={milestones}
        searchableMilestones={milestones}
        onMilestoneSearch={async () => {}}
        assigneePersonSearch={usePersonFieldSearch(mockPeople)}
        onTaskStatusChange={taskActions.onTaskStatusChange}
        onTaskCreate={taskActions.onTaskCreate}
        onTaskNameChange={taskActions.onTaskNameChange}
        onMilestoneCreate={handleMilestoneCreate}
        onTaskAssigneeChange={taskActions.onTaskAssigneeChange}
        onTaskDueDateChange={taskActions.onTaskDueDateChange}
        onMilestoneUpdate={() => {}}
        onMilestoneReorder={reorderMilestones}
        onTaskDelete={taskActions.onTaskDelete}
        onTaskDescriptionChange={taskActions.onTaskDescriptionChange}
        getTaskPageProps={taskActions.getTaskPageProps}
        richTextHandlers={createMockRichTextHandlers()}
        formattedTimePreferences={defaultFormattedTimePreferences}
        filters={filters}
        onFiltersChange={setFilters}
        statuses={statuses}
        onSaveCustomStatuses={(data) => {
          console.log("Statuses updated:", data.nextStatuses);
          console.log("Deleted status replacements:", data.deletedStatusReplacements);
          setStatuses(data.nextStatuses);
        }}
        tasksView={tasksView}
        onTasksViewChange={setTasksView}
        parentGoal={null}
        setParentGoal={() => {}}
        parentGoalSearch={mockParentGoalSearch}
        startedAt={startedAt}
        setStartedAt={setStartedAt}
        dueAt={dueAt}
        setDueAt={setDueAt}
        contributors={mockContributors}
        accessLevels={defaultProjectAccessLevels}
        setAccessLevels={() => undefined}
        otherPeopleWithAccess={{ people: [], loading: false, onRequestLoad: () => undefined }}
        championSearch={championSearch}
        reviewerSearch={reviewerSearch}
        newCheckInLink="#"
        checkIns={mockCheckIns}
        newDiscussionLink="#"
        currentUser={currentViewer}
        discussions={[]}
        onProjectDelete={() => {}}
        subscriptions={subscriptions}
      />
    );
  },
};

export const EmptyProject: Story = {
  render: () => {
    const championSearch = usePersonFieldSearch(people);
    const reviewerSearch = usePersonFieldSearch(people);
    const [tasks, setTasks] = useState<TaskBoardTypes.Task[]>([]);
    const [milestones, setMilestones] = useState<TaskBoardTypes.Milestone[]>([]);
    const [statuses, setStatuses] = useState<TaskBoardTypes.Status[]>(DEFAULT_STATUSES);
    const [tasksView, setTasksView] = useState<TaskBoardTypes.TaskDisplayMode>("list");
    const [startedAt, setStartedAt] = useState<DateField.ContextualDate | null>(null);
    const [dueAt, setDueAt] = useState<DateField.ContextualDate | null>(null);
    const [space, setSpace] = useState(defaultSpace);

    const handleMilestoneCreate = (newMilestoneData: ProjectPage.NewMilestonePayload) => {
      const milestoneId = `milestone-${Date.now()}-${Math.floor(Math.random() * 1000)}`;
      const newMilestone = { id: milestoneId, ...newMilestoneData };
      console.log("Milestone created:", newMilestone);

      // Add the new milestone to the milestones array
      setMilestones((prev) => [...prev, newMilestone]);
    };

    const handleMilestoneUpdate = (milestoneId: string, updates: TaskBoardTypes.UpdateMilestonePayload) => {
      console.log("Milestone updated:", milestoneId, updates);

      // Update the milestone in the milestones array
      const updatedMilestones = milestones.map((milestone) =>
        milestone.id === milestoneId ? { ...milestone, ...updates } : milestone,
      );
      setMilestones(updatedMilestones);
    };

    const subscriptions = useMockSubscriptions({ entityType: "project" });

    const taskActions = useMockTaskBoardActions({
      tasks,
      setTasks,
      statuses,
      subscriptions,
    });

    return (
      <ProjectPage
        workmapLink="#"
        closeLink="#"
        reopenLink="#"
        pauseLink="#"
        project={{ id: "project-2", name: "New Project" }}
        childrenCount={{
          tasksCount: 0,
          discussionsCount: 0,
          checkInsCount: 0,
          docsAndFilesCount: 0,
        }}
        description={asRichText("")}
        space={space}
        setSpace={setSpace}
        spaceSearch={spaceSearchFn}
        champion={null}
        setChampion={() => {}}
        status="on_track"
        state="active"
        closedAt={null}
        permissions={generatePermissions(true)}
        updateProjectName={async () => true}
        onDescriptionChange={async () => true}
        activityFeed={<div>Activity feed content</div>}
        tasks={tasks}
        kanbanState={taskActions.kanbanState}
        onTaskKanbanChange={taskActions.onTaskKanbanChange}
        milestones={milestones}
        searchableMilestones={milestones}
        onMilestoneSearch={async () => {}}
        assigneePersonSearch={usePersonFieldSearch(mockPeople)}
        onTaskStatusChange={taskActions.onTaskStatusChange}
        onTaskNameChange={taskActions.onTaskNameChange}
        onTaskCreate={taskActions.onTaskCreate}
        onMilestoneCreate={handleMilestoneCreate}
        onTaskAssigneeChange={taskActions.onTaskAssigneeChange}
        onTaskDueDateChange={taskActions.onTaskDueDateChange}
        onMilestoneUpdate={handleMilestoneUpdate}
        onMilestoneReorder={async () => {}}
        onTaskDelete={taskActions.onTaskDelete}
        onTaskDescriptionChange={taskActions.onTaskDescriptionChange}
        getTaskPageProps={taskActions.getTaskPageProps}
        richTextHandlers={createMockRichTextHandlers()}
        formattedTimePreferences={defaultFormattedTimePreferences}
        filters={[]}
        onFiltersChange={() => {}}
        statuses={statuses}
        onSaveCustomStatuses={(data) => {
          console.log("Statuses updated:", data.nextStatuses);
          console.log("Deleted status replacements:", data.deletedStatusReplacements);
          setStatuses(data.nextStatuses);
        }}
        tasksView={tasksView}
        onTasksViewChange={setTasksView}
        parentGoal={null}
        setParentGoal={() => {}}
        parentGoalSearch={mockParentGoalSearch}
        startedAt={startedAt}
        setStartedAt={setStartedAt}
        dueAt={dueAt}
        setDueAt={setDueAt}
        contributors={[]}
        accessLevels={defaultProjectAccessLevels}
        setAccessLevels={() => undefined}
        otherPeopleWithAccess={{ people: [], loading: false, onRequestLoad: () => undefined }}
        championSearch={championSearch}
        reviewerSearch={reviewerSearch}
        newCheckInLink="#"
        checkIns={[]}
        newDiscussionLink="#"
        currentUser={currentViewer}
        discussions={[]}
        onProjectDelete={() => {}}
        subscriptions={subscriptions}
      />
    );
  },
};

export const EmptyProjectReadOnly: Story = {
  render: () => {
    const championSearch = usePersonFieldSearch(people);
    const reviewerSearch = usePersonFieldSearch(people);
    const [tasks, setTasks] = useState<TaskBoardTypes.Task[]>([]);
    const [milestones] = useState<TaskBoardTypes.Milestone[]>([]);
    const [statuses] = useState<TaskBoardTypes.Status[]>(DEFAULT_STATUSES);
    const startedAt = null; // No start date for empty read-only project
    const dueAt = null; // No due date for empty read-only project
    const [space, setSpace] = useState(defaultSpace);
    const subscriptions = useMockSubscriptions({ entityType: "project" });

    const taskActions = useMockTaskBoardActions({
      tasks,
      setTasks,
      statuses,
      subscriptions,
    });

    return (
      <ProjectPage
        workmapLink="#"
        closeLink="#"
        reopenLink="#"
        pauseLink="#"
        project={{ id: "project-1", name: "Mobile App Redesign" }}
        childrenCount={{
          tasksCount: tasks.length,
          discussionsCount: mockDiscussions.length,
          checkInsCount: mockCheckIns.length,
          docsAndFilesCount: 0,
        }}
        description={asRichText("")}
        space={space}
        setSpace={setSpace}
        spaceSearch={spaceSearchFn}
        champion={null}
        setChampion={() => {}}
        status="on_track"
        state="active"
        closedAt={null}
        permissions={generatePermissions(false, {
          canView: true,
          canComment: true,
          canEdit: true,
        })}
        updateProjectName={async () => true}
        onDescriptionChange={async () => true}
        activityFeed={<div>Activity feed content</div>}
        tasks={tasks}
        kanbanState={taskActions.kanbanState}
        onTaskKanbanChange={taskActions.onTaskKanbanChange}
        milestones={milestones}
        searchableMilestones={milestones}
        onMilestoneSearch={async () => {}}
        assigneePersonSearch={usePersonFieldSearch(mockPeople)}
        onTaskStatusChange={taskActions.onTaskStatusChange}
        onTaskNameChange={taskActions.onTaskNameChange}
        onTaskCreate={taskActions.onTaskCreate}
        onMilestoneCreate={() => {}}
        onTaskAssigneeChange={taskActions.onTaskAssigneeChange}
        onTaskDueDateChange={taskActions.onTaskDueDateChange}
        onMilestoneUpdate={() => {}}
        onMilestoneReorder={async () => {}}
        onTaskDelete={taskActions.onTaskDelete}
        onTaskDescriptionChange={taskActions.onTaskDescriptionChange}
        getTaskPageProps={taskActions.getTaskPageProps}
        richTextHandlers={createMockRichTextHandlers()}
        formattedTimePreferences={defaultFormattedTimePreferences}
        filters={[]}
        onFiltersChange={() => {}}
        statuses={statuses}
        onSaveCustomStatuses={() => {}}
        tasksView="list"
        onTasksViewChange={() => {}}
        parentGoal={null}
        setParentGoal={() => {}}
        parentGoalSearch={mockParentGoalSearch}
        startedAt={startedAt}
        setStartedAt={() => {}}
        dueAt={dueAt}
        setDueAt={() => {}}
        contributors={[]}
        accessLevels={defaultProjectAccessLevels}
        setAccessLevels={() => undefined}
        otherPeopleWithAccess={{ people: [], loading: false, onRequestLoad: () => undefined }}
        championSearch={championSearch}
        reviewerSearch={reviewerSearch}
        newCheckInLink="#"
        checkIns={[]}
        newDiscussionLink="#"
        currentUser={currentViewer}
        discussions={[]}
        onProjectDelete={() => {}}
        subscriptions={subscriptions}
      />
    );
  },
};

export const PausedProject: Story = {
  render: () => {
    const championSearch = usePersonFieldSearch(people);
    const reviewerSearch = usePersonFieldSearch(people);
    const [tasks, setTasks] = useState([...mockTasks("project")]);
    const [milestones, setMilestones] = useState<TaskBoardTypes.Milestone[]>(Object.values(mockMilestones));
    const [filters, setFilters] = useState<TaskBoardTypes.FilterCondition[]>([]);
    const [statuses, setStatuses] = useState<TaskBoardTypes.Status[]>(DEFAULT_STATUSES);
    const [tasksView, setTasksView] = useState<TaskBoardTypes.TaskDisplayMode>("list");
    const [parentGoal, setParentGoal] = useState<ProjectPage.ParentGoal | null>({
      id: "1",
      name: "Improve Customer Experience",
      link: "/goals/1",
    });
    const [reviewer, setReviewer] = useState<ProjectPage.Person | null>(people[2] || null);
    const [startedAt, setStartedAt] = useState<DateField.ContextualDate | null>(() => {
      const startDate = new Date(2025, 2, 15); // March 15, 2025
      return createContextualDate(startDate, "day");
    });
    const [dueAt, setDueAt] = useState<DateField.ContextualDate | null>(() => {
      const oneMonthFromToday = new Date();
      oneMonthFromToday.setMonth(oneMonthFromToday.getMonth() + 1);
      return createContextualDate(oneMonthFromToday, "day");
    });
    const [space, setSpace] = useState(defaultSpace);

    const handleMilestoneCreate = (newMilestoneData: ProjectPage.NewMilestonePayload) => {
      const milestoneId = `milestone-${Date.now()}-${Math.floor(Math.random() * 1000)}`;
      const newMilestone = { id: milestoneId, ...newMilestoneData };
      console.log("Milestone created:", newMilestone);
      setMilestones((prev) => [...prev, newMilestone]);
    };

    const handleMilestoneUpdate = (milestoneId: string, updates: TaskBoardTypes.UpdateMilestonePayload) => {
      console.log("Milestone updated:", milestoneId, updates);
      const updatedMilestones = milestones.map((milestone) =>
        milestone.id === milestoneId ? { ...milestone, ...updates } : milestone,
      );
      setMilestones(updatedMilestones);

      const updatedTasks = tasks.map((task) => {
        if (task.milestone?.id === milestoneId) {
          return {
            ...task,
            milestone: { ...task.milestone, ...updates },
          };
        }
        return task;
      });
      setTasks(updatedTasks);
    };

    const subscriptions = useMockSubscriptions({ entityType: "project" });

    const taskActions = useMockTaskBoardActions({
      tasks,
      setTasks,
      statuses,
      subscriptions,
    });

    return (
      <ProjectPage
        workmapLink="#"
        closeLink="#"
        reopenLink="#"
        pauseLink="#"
        project={{ id: "project-3", name: "AI Chatbot Prototype" }}
        childrenCount={{
          tasksCount: tasks.length,
          discussionsCount: mockDiscussions.length,
          checkInsCount: mockCheckIns.length,
          docsAndFilesCount: 0,
        }}
        description={aiAssistantDescription}
        space={space}
        setSpace={setSpace}
        spaceSearch={spaceSearchFn}
        champion={people[0] || null}
        setChampion={() => {}}
        reviewer={reviewer}
        setReviewer={setReviewer}
        status="paused"
        state="paused"
        closedAt={null}
        permissions={generatePermissions(true)}
        updateProjectName={async () => true}
        onDescriptionChange={async () => true}
        activityFeed={<div>Activity feed content</div>}
        tasks={tasks}
        kanbanState={taskActions.kanbanState}
        onTaskKanbanChange={taskActions.onTaskKanbanChange}
        milestones={milestones}
        searchableMilestones={milestones}
        onMilestoneSearch={async () => {}}
        assigneePersonSearch={usePersonFieldSearch(mockPeople)}
        onTaskCreate={taskActions.onTaskCreate}
        onTaskNameChange={taskActions.onTaskNameChange}
        onMilestoneCreate={handleMilestoneCreate}
        onTaskAssigneeChange={taskActions.onTaskAssigneeChange}
        onTaskDueDateChange={taskActions.onTaskDueDateChange}
        onTaskStatusChange={taskActions.onTaskStatusChange}
        onTaskDelete={taskActions.onTaskDelete}
        onTaskDescriptionChange={taskActions.onTaskDescriptionChange}
        getTaskPageProps={taskActions.getTaskPageProps}
        onMilestoneUpdate={handleMilestoneUpdate}
        onMilestoneReorder={async () => {}}
        richTextHandlers={createMockRichTextHandlers()}
        formattedTimePreferences={defaultFormattedTimePreferences}
        filters={filters}
        onFiltersChange={setFilters}
        statuses={statuses}
        onSaveCustomStatuses={(data) => {
          console.log("Statuses updated:", data.nextStatuses);
          console.log("Deleted status replacements:", data.deletedStatusReplacements);
          setStatuses(data.nextStatuses);
        }}
        tasksView={tasksView}
        onTasksViewChange={setTasksView}
        parentGoal={parentGoal}
        setParentGoal={setParentGoal}
        parentGoalSearch={mockParentGoalSearch}
        startedAt={startedAt}
        setStartedAt={setStartedAt}
        dueAt={dueAt}
        setDueAt={setDueAt}
        contributors={mockContributors}
        accessLevels={defaultProjectAccessLevels}
        setAccessLevels={() => undefined}
        otherPeopleWithAccess={{ people: [], loading: false, onRequestLoad: () => undefined }}
        championSearch={championSearch}
        reviewerSearch={reviewerSearch}
        newCheckInLink="#"
        checkIns={mockCheckIns}
        newDiscussionLink="#"
        currentUser={currentViewer}
        discussions={[]}
        onProjectDelete={() => {}}
        subscriptions={subscriptions}
      />
    );
  },
};

export const ClosedProject: Story = {
  render: () => {
    const championSearch = usePersonFieldSearch(people);
    const reviewerSearch = usePersonFieldSearch(people);
    const [tasks, setTasks] = useState([...mockTasks("project")]);
    // All milestones completed for closed project
    const completedMilestones = Object.values(mockMilestones).map((milestone) => ({
      ...milestone,
      status: "done" as const,
    }));
    const [milestones] = useState<TaskBoardTypes.Milestone[]>(completedMilestones);
    const [parentGoal] = useState<ProjectPage.ParentGoal | null>({
      id: "2",
      name: "Operately is a competitive goal-tracking solution",
      link: "/goals/2",
    });
    const [reviewer] = useState<ProjectPage.Person | null>(people[1] || null);
    const [space, setSpace] = useState(defaultSpace);
    const startedAt = createContextualDate("2025-03-01", "day"); // March 1, 2025
    const dueAt = createContextualDate("2025-05-26", "day"); // June 26, 2025
    const closedAt = new Date(2025, 5, 26); // June 26, 2025

    const subscriptions = useMockSubscriptions({ entityType: "project" });

    const taskActions = useMockTaskBoardActions({
      tasks,
      setTasks,
      statuses: DEFAULT_STATUSES,
      subscriptions,
    });

    return (
      <ProjectPage
        workmapLink="#"
        closeLink="#"
        reopenLink="#"
        pauseLink="#"
        project={{ id: "project-4", name: "Work Map GA" }}
        childrenCount={{
          tasksCount: tasks.length,
          discussionsCount: mockDiscussions.length,
          checkInsCount: mockCheckIns.length,
          docsAndFilesCount: 0,
        }}
        description={workMapsRolloutDescription}
        space={space}
        setSpace={setSpace}
        spaceSearch={spaceSearchFn}
        champion={people[0] || null}
        setChampion={() => {}}
        reviewer={reviewer}
        setReviewer={() => {}}
        status="achieved"
        state="closed"
        closedAt={closedAt}
        retrospectiveLink="/projects/work-map-ga/retrospective"
        permissions={generatePermissions(false, {
          canView: true,
          canComment: true,
          canEdit: true,
        })}
        updateProjectName={async () => true}
        onDescriptionChange={async () => true}
        activityFeed={<div>Activity feed content</div>}
        tasks={tasks}
        kanbanState={taskActions.kanbanState}
        onTaskKanbanChange={taskActions.onTaskKanbanChange}
        milestones={milestones}
        searchableMilestones={milestones}
        onMilestoneSearch={async () => {}}
        assigneePersonSearch={usePersonFieldSearch(mockPeople)}
        onTaskStatusChange={taskActions.onTaskStatusChange}
        onTaskNameChange={taskActions.onTaskNameChange}
        onTaskCreate={taskActions.onTaskCreate}
        onMilestoneCreate={() => {}}
        onTaskAssigneeChange={taskActions.onTaskAssigneeChange}
        onTaskDueDateChange={taskActions.onTaskDueDateChange}
        onMilestoneUpdate={() => {}}
        onMilestoneReorder={async () => {}}
        onTaskDelete={taskActions.onTaskDelete}
        onTaskDescriptionChange={taskActions.onTaskDescriptionChange}
        getTaskPageProps={taskActions.getTaskPageProps}
        filters={[]}
        onFiltersChange={() => {}}
        statuses={DEFAULT_STATUSES}
        onSaveCustomStatuses={() => {}}
        tasksView="list"
        onTasksViewChange={() => {}}
        richTextHandlers={createMockRichTextHandlers()}
        formattedTimePreferences={defaultFormattedTimePreferences}
        parentGoal={parentGoal}
        setParentGoal={() => {}}
        parentGoalSearch={mockParentGoalSearch}
        startedAt={startedAt}
        setStartedAt={() => {}}
        dueAt={dueAt}
        setDueAt={() => {}}
        contributors={mockContributors}
        accessLevels={defaultProjectAccessLevels}
        setAccessLevels={() => undefined}
        otherPeopleWithAccess={{ people: [], loading: false, onRequestLoad: () => undefined }}
        championSearch={championSearch}
        reviewerSearch={reviewerSearch}
        newCheckInLink="#"
        checkIns={mockCheckIns}
        newDiscussionLink="#"
        currentUser={currentViewer}
        discussions={[]}
        onProjectDelete={() => {}}
        subscriptions={subscriptions}
      />
    );
  },
};

export const ProjectWithoutSpace: Story = {
  render: () => {
    const [tasks, setTasks] = useState([...mockTasks("project")]);
    // Use dynamic, short-horizon milestones to encourage manageable scopes
    const initialMilestones: TaskBoardTypes.Milestone[] = [
      {
        id: "m1",
        name: "Kickoff Complete",
        dueDate: createContextualDate(daysAgo(7), "day"),
        hasDescription: true,
        hasComments: true,
        commentCount: 2,
        status: "done",
        link: "#",
        kanbanLink: "#",
      },
      {
        id: "m2",
        name: "Usability Test Round 1",
        dueDate: createContextualDate(addDays(new Date(), 7), "day"),
        hasDescription: true,
        hasComments: false,
        status: "pending",
        link: "#",
        kanbanLink: "#",
      },
      {
        id: "m3",
        name: "Beta Release",
        dueDate: createContextualDate(addDays(new Date(), 21), "day"),
        hasDescription: false,
        hasComments: false,
        status: "pending",
        link: "#",
        kanbanLink: "#",
      },
    ];
    const { milestones, setMilestones, reorderMilestones } = useMockMilestoneOrdering({ initialMilestones });
    const [filters, setFilters] = useState<TaskBoardTypes.FilterCondition[]>([]);
    const [statuses, setStatuses] = useState<TaskBoardTypes.Status[]>(DEFAULT_STATUSES);
    const [tasksView, setTasksView] = useState<TaskBoardTypes.TaskDisplayMode>("list");
    const [reviewer, _] = useState<ProjectPage.Person | null>(people[2] || null);
    const [startedAt, setStartedAt] = useState<DateField.ContextualDate | null>(() =>
      createContextualDate(daysAgo(7), "day"),
    );
    const [dueAt, setDueAt] = useState<DateField.ContextualDate | null>(() =>
      createContextualDate(addDays(new Date(), 21), "day"),
    );

    const handleMilestoneCreate = (newMilestoneData: ProjectPage.NewMilestonePayload) => {
      const milestoneId = `milestone-${Date.now()}-${Math.floor(Math.random() * 1000)}`;
      const newMilestone = { id: milestoneId, ...newMilestoneData };
      console.log("Milestone created:", newMilestone);

      // Add the new milestone to the milestones array
      setMilestones((prev) => [...prev, newMilestone]);
    };

    const handleMilestoneUpdate = (milestoneId: string, updates: TaskBoardTypes.UpdateMilestonePayload) => {
      console.log("Milestone updated:", milestoneId, updates);

      // Update the milestone in the milestones array
      const updatedMilestones = milestones.map((milestone) =>
        milestone.id === milestoneId ? { ...milestone, ...updates } : milestone,
      );
      setMilestones(updatedMilestones);

      const updatedTasks = tasks.map((task) => {
        if (task.milestone?.id === milestoneId) {
          return {
            ...task,
            milestone: { ...task.milestone, ...updates },
          };
        }
        return task;
      });
      setTasks(updatedTasks);
    };

    const subscriptions = useMockSubscriptions({ entityType: "project" });

    const taskActions = useMockTaskBoardActions({
      tasks,
      setTasks,
      statuses,
      subscriptions,
    });

    return (
      <ProjectPage
        homeLink="/home"
        closeLink="#"
        reopenLink="#"
        pauseLink="#"
        project={{ id: "project-no-space", name: "Project Without Space" }}
        childrenCount={{
          tasksCount: tasks.length,
          discussionsCount: mockDiscussions.length,
          checkInsCount: mockCheckIns.length,
          docsAndFilesCount: 0,
        }}
        description={
          asRichText(
            "This project demonstrates a project that is not associated with any space. It should function normally but without space navigation or space-related context.",
          ) as any
        }
        champion={people[4] || null}
        reviewer={reviewer}
        status="on_track"
        state="active"
        closedAt={null}
        permissions={generatePermissions(true)}
        updateProjectName={async () => true}
        onDescriptionChange={async () => true}
        activityFeed={<div>Activity feed content</div>}
        tasks={tasks}
        kanbanState={taskActions.kanbanState}
        onTaskKanbanChange={taskActions.onTaskKanbanChange}
        milestones={milestones}
        searchableMilestones={milestones}
        onMilestoneSearch={async () => {}}
        assigneePersonSearch={usePersonFieldSearch(mockPeople)}
        onTaskCreate={taskActions.onTaskCreate}
        onTaskNameChange={taskActions.onTaskNameChange}
        onMilestoneCreate={handleMilestoneCreate}
        onTaskAssigneeChange={taskActions.onTaskAssigneeChange}
        onTaskDueDateChange={taskActions.onTaskDueDateChange}
        onTaskStatusChange={taskActions.onTaskStatusChange}
        onTaskDelete={taskActions.onTaskDelete}
        onTaskDescriptionChange={taskActions.onTaskDescriptionChange}
        getTaskPageProps={taskActions.getTaskPageProps}
        onMilestoneUpdate={handleMilestoneUpdate}
        onMilestoneReorder={reorderMilestones}
        richTextHandlers={createMockRichTextHandlers()}
        formattedTimePreferences={defaultFormattedTimePreferences}
        filters={filters}
        onFiltersChange={setFilters}
        statuses={statuses}
        onSaveCustomStatuses={(data) => {
          console.log("Statuses updated:", data.nextStatuses);
          console.log("Deleted status replacements:", data.deletedStatusReplacements);
          setStatuses(data.nextStatuses);
        }}
        tasksView={tasksView}
        onTasksViewChange={setTasksView}
        parentGoal={null}
        setParentGoal={() => {}}
        parentGoalSearch={mockParentGoalSearch}
        startedAt={startedAt}
        setStartedAt={setStartedAt}
        dueAt={dueAt}
        setDueAt={setDueAt}
        contributors={mockContributors}
        accessLevels={defaultProjectAccessLevels}
        setAccessLevels={() => undefined}
        otherPeopleWithAccess={{ people: [], loading: false, onRequestLoad: () => undefined }}
        newCheckInLink="#"
        checkIns={mockCheckIns}
        newDiscussionLink="#"
        currentUser={currentViewer}
        discussions={mockDiscussions}
        onProjectDelete={() => {}}
        subscriptions={subscriptions}
      />
    );
  },
};

export const WithDocsAndFiles: Story = {
  parameters: {
    reactRouter: {
      path: "/projects/project-1?tab=docs-and-files",
      routePath: "/projects/:id",
    },
  },
  render: () => <ProjectPageWithDocsAndFilesStory storyData={docsAndFilesStoryData} />,
};

export const WithDocsAndFilesNoOpenDrafts: Story = {
  parameters: {
    reactRouter: {
      path: "/projects/project-1?tab=docs-and-files",
      routePath: "/projects/:id",
    },
  },
  render: () => <ProjectPageWithDocsAndFilesStory storyData={docsAndFilesStoryData} includeDrafts={false} />,
};
