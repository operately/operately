import type { WorkMapItem } from "@/api";
import { Paths } from "@/routes/paths";
import { convertToWorkMapItems } from ".";

const goal: WorkMapItem = {
  __typename: "work_map_item",
  id: "goal-1",
  name: "Launch",
  type: "goal",
  parentId: null,
  state: "active",
  status: "pending",
  taskStatus: null,
  progress: 0,
  space: { __typename: "space", id: "1cdfcb8d-a332-47b1-b589-a1f1f1a9d4bb", name: "View space" },
  spacePath: "/spaces/view-space",
  project: null,
  projectPath: null,
  owner: null,
  ownerPath: null,
  reviewer: null,
  reviewerPath: null,
  nextStep: "",
  isNew: false,
  completedOn: null,
  assignedAt: null,
  timeframe: null,
  milestones: [],
  targets: [],
  checklist: [],
  children: [],
  itemPath: "/goals/goal-1",
  privacy: "internal",
};

it("checks each destination space, including nested goals, independently of goal access", () => {
  const child = {
    ...goal,
    id: "goal-2",
    parentId: goal.id,
    space: { __typename: "space" as const, id: "2cdfcb8d-a332-47b1-b589-a1f1f1a9d4bb", name: "Edit space" },
  };
  const paths = new Paths({ companyId: "company" });
  const [parent] = convertToWorkMapItems(
    paths,
    [{ ...goal, children: [child, { ...child, id: "goal-3", space: null }] }],
    ["2cdfcb8d-a332-47b1-b589-a1f1f1a9d4bb"],
  );

  expect(parent?.canAddChildren).toBe(false);
  expect(parent?.children.map((item) => item.canAddChildren)).toEqual([true, false]);
});

it("keeps hidden KPI targets out of nested progress and next steps on the legacy map", () => {
  const manual = { __typename: "target" as const, name: "Manual", index: 1, from: 0, value: 5, to: 10 };
  const measured = { ...manual, name: "Measured", index: 0, baselinePeriod: "2026-10-01", value: 9 };
  const item = {
    ...goal,
    progress: 80,
    nextStep: "Measured",
    targets: [measured, manual],
    checklist: [
      {
        __typename: "goal_check" as const,
        id: "check",
        name: "Ready",
        completed: true,
        index: 0,
        insertedAt: "2026-10-01T00:00:00Z",
        updatedAt: "2026-10-01T00:00:00Z",
      },
    ],
  };
  const paths = new Paths({ companyId: "company" });
  const parent = { ...goal, children: [item] };
  expect(convertToWorkMapItems(paths, [parent])[0]?.children[0]).toMatchObject({
    targets: [manual],
    progress: 75,
    nextStep: "Manual",
  });
  expect(convertToWorkMapItems(paths, [parent], [], true)[0]?.children[0]).toMatchObject({
    targets: [measured, manual],
    progress: 80,
    nextStep: "Measured",
  });
});
