import React from "react";
import { render } from "@testing-library/react";
import { MemoryRouter } from "react-router";

import { defaultFormattedTimePreferences } from "../FormattedTime";
import { createMockRichTextHandlers } from "../utils/storybook/richEditor";
import { Timeline } from "./Timeline";
import type { TaskAssignmentActivity, TaskStatusChangeActivity, TimelineItem } from "./types";

const author = { id: "maya", fullName: "Maya Park", profileLink: "/maya", avatarUrl: null };
const other = { ...author, id: "sam", fullName: "Sam", profileLink: "/sam" };
const assignment: TaskAssignmentActivity = {
  type: "task_assignee_updating",
  id: "assignment",
  author,
  assignee: author,
  action: "assigned",
  insertedAt: "2026-12-01T12:00:00Z",
  page: "task",
  taskName: "Review pricing",
};
const status: TaskStatusChangeActivity = {
  type: "task_status_updating",
  id: "status",
  author,
  fromStatus: null,
  toStatus: { id: "started", label: "In progress", value: "started", icon: "circleDot", color: "blue", index: 1 },
  insertedAt: "2026-12-01T12:00:01Z",
  page: "task",
  taskName: "Review pricing",
};

function renderUpdates(
  first: TaskAssignmentActivity,
  second: TaskStatusChangeActivity,
  between: TimelineItem[] = [],
  filters?: Timeline.Props["filters"],
) {
  const { container } = render(
    <MemoryRouter>
      <Timeline
        filters={filters}
        items={[{ type: "task-activity", value: first }, ...between, { type: "task-activity", value: second }]}
        currentUser={author}
        canComment={false}
        commentParentType="task"
        richTextHandlers={createMockRichTextHandlers()}
        onAddComment={jest.fn()}
        onEditComment={jest.fn()}
        onDeleteComment={jest.fn()}
        formattedTimePreferences={defaultFormattedTimePreferences}
      />
    </MemoryRouter>,
  );
  return container.querySelectorAll('[data-test-id="timeline-activity"]');
}

it("combines a self-assignment and immediate status change without losing the author or status", () => {
  const rows = renderUpdates(assignment, status);
  expect(rows).toHaveLength(1);
  expect(rows[0]?.querySelector("a")?.getAttribute("href")).toBe("/maya");
  expect(rows[0]?.textContent).toContain("assigned themselves");
  expect(rows[0]?.textContent).toContain("In progress");
});

it.each<[TaskAssignmentActivity, TaskStatusChangeActivity]>([
  [{ ...assignment, assignee: other }, status],
  [assignment, { ...status, author: other }],
  [assignment, { ...status, insertedAt: "2026-12-01T12:02:00Z" }],
  [{ ...assignment, action: "unassigned" }, status],
  [
    { ...assignment, page: "milestone" },
    { ...status, page: "milestone" },
  ],
])("keeps unrelated updates separate %#", (first, second) => {
  expect(renderUpdates(first, second)).toHaveLength(2);
});

it("never groups across a comment", () => {
  const rows = renderUpdates(assignment, status, [
    {
      type: "comment",
      value: {
        id: "comment",
        author: other,
        content: JSON.stringify({ type: "doc", content: [{ type: "paragraph" }] }),
        insertedAt: assignment.insertedAt,
        reactions: [],
      },
    },
  ]);
  expect(rows).toHaveLength(2);
});

it("keeps the assignment when the status change falls outside the date filter", () => {
  const rows = renderUpdates(assignment, status, [], {
    showActivities: true,
    showComments: true,
    dateRange: { start: assignment.insertedAt, end: assignment.insertedAt },
  });
  expect(rows).toHaveLength(1);
  expect(rows[0]?.textContent).not.toContain("In progress");
});
