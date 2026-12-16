import type { Activity, TaskStatus } from "@/api";
import { Paths } from "@/routes/paths";
import { parseActivitiesForTurboUi } from "./feed";

const paths = new Paths({ companyId: "acme" });
const pending = taskStatus("pending", "Pending", "gray", false, 0);
const inProgress = taskStatus("in_progress", "In progress", "blue", false, 1);
const canceled = taskStatus("canceled", "Canceled", "red", true, 2);
const done = taskStatus("done", "Done", "green", true, 3);
const shipped = taskStatus("shipped", "Shipped", "green", true, 4);

describe("parseActivitiesForTurboUi", () => {
  it("shows a transition to a custom completed status in a milestone feed using its saved snapshots", () => {
    const activity = statusActivity(inProgress, shipped);

    expect(parseActivitiesForTurboUi(paths, [activity], "milestone")).toEqual([
      expect.objectContaining({
        id: activity.id,
        type: "task_status_updating",
        page: "milestone",
        taskName: "Review launch checklist",
        insertedAt: activity.insertedAt,
        author: expect.objectContaining({ id: activity.author?.id }),
        fromStatus: expect.objectContaining(inProgress),
        toStatus: expect.objectContaining(shipped),
      }),
    ]);
  });

  it.each([
    ["ordinary progress changes", pending, inProgress],
    ["cancellations", inProgress, canceled],
    ["reopens", done, pending],
    ["moves between completed statuses", done, shipped],
    ["changes to open green statuses", pending, taskStatus("ready", "Ready", "green", false, 5)],
  ])("omits %s from a milestone feed", (_description, oldStatus, newStatus) => {
    expect(parseActivitiesForTurboUi(paths, [statusActivity(oldStatus, newStatus)], "milestone")).toEqual([]);
  });

  it("keeps ordinary progress changes in the task timeline", () => {
    expect(parseActivitiesForTurboUi(paths, [statusActivity(pending, inProgress)], "task")).toEqual([
      expect.objectContaining({
        type: "task_status_updating",
        page: "task",
        fromStatus: expect.objectContaining(pending),
        toStatus: expect.objectContaining(inProgress),
      }),
    ]);
  });
});

function taskStatus(
  value: string,
  label: string,
  color: TaskStatus["color"],
  closed: boolean,
  index: number,
): TaskStatus {
  return { __typename: "task_status", id: `status-${value}`, value, label, color, closed, index };
}

function statusActivity(oldStatus: TaskStatus, newStatus: TaskStatus): Activity {
  return {
    __typename: "activity",
    id: "activity-1",
    action: "task_status_updating",
    insertedAt: "2026-12-16T12:00:00Z",
    author: {
      __typename: "person",
      id: "person-1",
      fullName: "Sam Lee",
      title: "Engineer",
      email: "sam@example.com",
      avatarUrl: null,
      type: "company_member",
    },
    content: {
      __typename: "activity_content_task_status_updating",
      name: "Review launch checklist",
      task: null,
      project: null,
      space: { __typename: "space", id: "space-1", name: "Engineering" },
      oldStatus,
      newStatus,
    },
  };
}
