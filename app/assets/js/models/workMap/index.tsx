import Api, { WorkMapItem } from "@/api";
import { compareIds, includesId, Paths, usePaths } from "@/routes/paths";
import { assertPresent } from "@/utils/assertions";
import React from "react";
import { WorkMap } from "turboui";
import { invalidateWorkMapQueries } from "./workMapLifecycle";
import { useMutation, useQueryClient } from "@tanstack/react-query";
import { manualTargetSummary } from "../goals/manualTargetSummary";
import { accessLevelAsNumber } from "../goals";
import { parseContextualDate } from "../contextualDates";
import { parseTaskStatusForTurboUi, parseTaskStatusesForTurboUi } from "../tasks";
import { parseSpaceForTurboUI } from "../spaces";

/**
 * Converts an API WorkMapItem to the TurboUI WorkMap.Item type
 * This handles type differences including nullable fields and ensures
 * the structure matches exactly what the TurboUI component expects
 */

export function convertToWorkMapItems(
  paths: Paths,
  items: WorkMapItem[],
  editableSpaceIds: string[] = [],
  showKpiTargets = false,
): WorkMap.Item[] {
  return items.map((item) => convertToWorkMapItem(paths, item, editableSpaceIds, showKpiTargets));
}

function convertToWorkMapItem(
  paths: Paths,
  item: WorkMapItem,
  editableSpaceIds: string[],
  showKpiTargets: boolean,
): WorkMap.Item {
  const manual = showKpiTargets ? null : manualTargetSummary(item.targets, item.checklist);
  return {
    ...item,
    // Creating children requires access to the destination space, independently of access to the goal.
    canAddChildren: includesId(editableSpaceIds, item.space?.id),
    space: item.space ? parseSpaceForTurboUI(paths, item.space) : null,
    spacePath: item.spacePath,
    taskStatus: parseTaskStatusForTurboUi(item.taskStatus),
    taskCompletion: item.taskCompletion ?? null,
    taskStatuses: parseTaskStatusesForTurboUi(item.taskStatuses),
    timeframe: convertTimeframe(item.timeframe),
    milestones: (item.milestones || []).map((milestone) => ({
      id: milestone.id,
      name: milestone.title,
      status: milestone.status,
      dueDate: parseContextualDate(milestone.timeframe?.contextualEndDate),
      link: paths.projectMilestonePath(milestone.id),
    })),
    targets: manual?.targets ?? item.targets ?? [],
    progress: manual?.progress ?? item.progress,
    nextStep: manual?.nextStep ?? item.nextStep,
    checklist: item.checklist || [],
    children: item.children.map((c) => convertToWorkMapItem(paths, c, editableSpaceIds, showKpiTargets)),
  };
}

const convertTimeframe = (timeframe: WorkMapItem["timeframe"]) => {
  if (!timeframe) return null;

  return {
    startDate: parseContextualDate(timeframe.contextualStartDate),
    endDate: parseContextualDate(timeframe.contextualEndDate),
  };
};

export type { WorkMapItem };
export * from "./workMapSettingsLifecycle";
export * from "./useSaveWorkMapDefaultView";
export { invalidateWorkMapQueries };

interface WorkMapItemOptions {
  projectChampionId?: string;
  optimistic?: boolean;
  spaceId?: string;
}

type NewItem = WorkMapItem & { isPending: boolean };
type AddItemProps = Parameters<WorkMap.AddNewItemFn>[0];

export function useWorkMapItems(
  initialItems: WorkMapItem[] = [],
  options: WorkMapItemOptions = {},
): [WorkMapItem[], WorkMap.AddNewItemFn] {
  const paths = usePaths();
  const queryClient = useQueryClient();
  const [additions, setAdditions] = React.useState<NewItem[]>([]);
  const nextId = React.useRef(0);
  const creates = React.useRef({ pending: 0, changed: false });

  const saveGoal = useMutation(Api.goals.createMutationOptions());
  const saveProject = useMutation(Api.projects.createMutationOptions());
  const createFromTemplate = useMutation(Api.project_templates.createProjectMutationOptions());

  // The legacy map replaces all local additions when its source or scope changes.
  React.useEffect(() => {
    if (!options.optimistic) setAdditions((rows) => (rows.length ? [] : rows));
  }, [initialItems, options.optimistic]);

  // A refresh can finish between two saves. Keep each local row until the map returns its real ID.
  const local = React.useMemo(
    () => additions.filter((item) => item.isPending || !containsItem(initialItems, item.id)),
    [initialItems, additions],
  );
  React.useEffect(() => {
    if (local.length !== additions.length) setAdditions((rows) => (rows === additions ? local : rows));
  }, [local, additions]);

  const items = React.useMemo(() => local.reduce(insertItem, initialItems), [local, initialItems]);

  async function create(props: AddItemProps) {
    const input = {
      name: props.name,
      spaceId: props.space.id,
      anonymousAccessLevel: 0 as const,
      companyAccessLevel: accessLevelAsNumber(props.accessLevels.company),
      spaceAccessLevel: accessLevelAsNumber(props.accessLevels.space),
    };
    if (props.type === "goal") {
      const { goal } = await saveGoal.mutateAsync({ ...input, parentGoalId: props.parentId });
      assertPresent(goal, "Created goal is missing");
      return goal.id;
    }

    if (props.templateId) {
      assertPresent(props.startDate, "Project template requires a start date");
      const { project } = await createFromTemplate.mutateAsync({
        ...input,
        goalId: props.parentId,
        templateId: props.templateId,
        startDate: props.startDate,
      });
      return project.id;
    }
    const { project } = await saveProject.mutateAsync({
      ...input,
      goalId: props.parentId,
      championId: options.projectChampionId,
    });
    return project.id;
  }

  const addItem: WorkMap.AddNewItemFn = async (props) => {
    const inScope = !options.spaceId || compareIds(options.spaceId, props.space.id);
    const pending = inScope ? newItem(props, `pending:${++nextId.current}`) : null;
    if (options.optimistic && pending) setAdditions((rows) => [...rows, pending]);

    creates.current.pending++;
    try {
      const id = await create(props);
      creates.current.changed = true;
      if (!pending) return { id };

      const itemPath = props.type === "goal" ? paths.goalPath(id) : paths.projectPath(id);
      const spacePath = paths.spaceWorkMapPath(props.space.id);
      const saved = { ...pending, id, itemPath, spacePath, isPending: false };
      setAdditions((rows) =>
        options.optimistic ? rows.map((row) => (row.id === pending.id ? saved : row)) : [...rows, saved],
      );
      return { id };
    } catch (error) {
      if (options.optimistic && pending) setAdditions((rows) => rows.filter((row) => row.id !== pending.id));
      throw error;
    } finally {
      // A refresh during Create more can return a sibling before its temporary ID has been replaced.
      creates.current.pending--;
      if (creates.current.pending === 0 && creates.current.changed) {
        creates.current.changed = false;
        void invalidateWorkMapQueries(queryClient);
      }
    }
  };

  return [items, addItem];
}

function newItem(props: AddItemProps, id: string): NewItem {
  return {
    __typename: "work_map_item",
    id,
    type: props.type,
    name: props.name,
    space: { __typename: "space", id: props.space.id, name: props.space.name },
    spacePath: null,
    project: null,
    projectPath: null,
    parentId: props.parentId,
    state: "active",
    taskStatus: null,
    status: "pending",
    progress: 0,
    taskCompletion: null,
    owner: null,
    ownerPath: null,
    reviewer: null,
    reviewerPath: null,
    nextStep: "",
    timeframe: null,
    milestones: [],
    targets: [],
    checklist: [],
    children: [],
    isNew: true,
    isPending: true,
    insertedAt: new Date().toISOString(),
    completedOn: null,
    assignedAt: null,
    itemPath: "",
    privacy: calcPrivacyLevel(
      accessLevelAsNumber(props.accessLevels.company),
      accessLevelAsNumber(props.accessLevels.space),
    ),
  };
}

function containsItem(items: WorkMapItem[], id: string): boolean {
  return items.some((item) => compareIds(item.id, id) || containsItem(item.children, id));
}

function insertItem(items: WorkMapItem[], item: WorkMapItem): WorkMapItem[] {
  if (!item.parentId) return [...items, item];

  return items.map((parent) => {
    if (compareIds(parent.id, item.parentId)) return { ...parent, children: [...parent.children, item] };
    if (!parent.children.length) return parent;
    return { ...parent, children: insertItem(parent.children, item) };
  });
}

function calcPrivacyLevel(companyAccessLevel: number, spaceAccessLevel: number): WorkMap.Item["privacy"] {
  if (companyAccessLevel === 0 && spaceAccessLevel === 0) {
    return "secret";
  }

  if (companyAccessLevel === 0 && spaceAccessLevel > 0) {
    return "confidential";
  }

  if (companyAccessLevel > 0 && spaceAccessLevel > 0) {
    return "internal";
  }

  throw new Error("Invalid access levels for privacy calculation");
}
