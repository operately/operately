import Api, { WorkMapItem } from "@/api";
import { includesId, Paths, usePaths } from "@/routes/paths";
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
}

export function useWorkMapItems(
  initialItems: WorkMapItem[] = [],
  options: WorkMapItemOptions = {},
): [WorkMapItem[], WorkMap.AddNewItemFn] {
  const paths = usePaths();
  const queryClient = useQueryClient();

  const [items, setItems] = React.useState<WorkMapItem[]>(initialItems);
  const inject = useItemInjector(setItems);

  const saveGoal = useMutation({
    ...Api.goals.createMutationOptions(),
    onSuccess: () => void invalidateWorkMapQueries(queryClient),
  });
  const saveProject = useMutation({
    ...Api.projects.createMutationOptions(),
    onSuccess: () => void invalidateWorkMapQueries(queryClient),
  });
  const createFromTemplate = useMutation({
    ...Api.project_templates.createProjectMutationOptions(),
    onSuccess: () => void invalidateWorkMapQueries(queryClient),
  });

  // If props change, update the items state
  React.useEffect(() => {
    setItems(initialItems);
  }, [initialItems]);

  const addNewGoal: WorkMap.AddNewItemFn = async (props) => {
    const res = await saveGoal.mutateAsync({
      name: props.name,
      spaceId: props.space.id,
      anonymousAccessLevel: 0,
      companyAccessLevel: accessLevelAsNumber(props.accessLevels.company),
      spaceAccessLevel: accessLevelAsNumber(props.accessLevels.space),
      parentGoalId: props.parentId || null,
    });

    const item: WorkMapItem = {
      __typename: "work_map_item",
      id: res.goal!.id!,
      type: "goal",
      name: props.name,
      space: { __typename: "space", id: props.space.id, name: props.space.name },
      spacePath: props.space.link,
      project: null,
      projectPath: null,
      parentId: props.parentId || null,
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
      completedOn: null,
      assignedAt: null,
      itemPath: paths.goalPath(res.goal!.id!),
      privacy: calcPrivacyLevel(
        accessLevelAsNumber(props.accessLevels.company),
        accessLevelAsNumber(props.accessLevels.space),
      ),
    };

    inject(item);

    return { id: res.goal!.id! };
  };

  const addNewProject: WorkMap.AddNewItemFn = async (props) => {
    const accessLevels = {
      anonymousAccessLevel: 0 as const,
      companyAccessLevel: accessLevelAsNumber(props.accessLevels.company),
      spaceAccessLevel: accessLevelAsNumber(props.accessLevels.space),
    };

    const res = props.templateId
      ? await createFromTemplate.mutateAsync({
          name: props.name,
          spaceId: props.space.id,
          goalId: props.parentId || null,
          templateId: props.templateId,
          startDate: props.startDate!,
          ...accessLevels,
        })
      : await saveProject.mutateAsync({
          name: props.name,
          spaceId: props.space.id,
          goalId: props.parentId || null,
          championId: options.projectChampionId,
          ...accessLevels,
        });

    const item: WorkMapItem = {
      __typename: "work_map_item",
      id: res.project!.id!,
      type: "project",
      name: props.name,
      space: { __typename: "space", id: props.space.id, name: props.space.name },
      spacePath: props.space.link,
      project: null,
      projectPath: null,
      parentId: props.parentId || null,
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
      completedOn: null,
      assignedAt: null,
      itemPath: paths.projectPath(res.project!.id!),
      privacy: calcPrivacyLevel(accessLevels.companyAccessLevel, accessLevels.spaceAccessLevel),
    };

    inject(item);

    return { id: res.project!.id! };
  };

  const addItem: WorkMap.AddNewItemFn = async (props) => {
    if (props.type === "goal") {
      return addNewGoal(props);
    } else if (props.type === "project") {
      return addNewProject(props);
    } else {
      throw new Error(`Unknown item type: ${props.type}`);
    }
  };

  return [items, addItem] as const;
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

// A utility function to inject a new item into the work map.
//
// It recursively finds the parent item by `parentId` and adds the new item to its `children` array.
// If no `parentId` is provided, it adds the item as a root item.
//
function useItemInjector(setItems: React.Dispatch<React.SetStateAction<WorkMapItem[]>>) {
  return (item: WorkMapItem) => {
    setItems((prevItems) => {
      // Helper to recursively add the item to the correct parent
      function addToParent(items: WorkMapItem[]): WorkMapItem[] {
        return items.map((i) => {
          if (i.id === item.parentId) {
            return {
              ...i,
              children: [...i.children, item],
            };
          }
          return {
            ...i,
            children: addToParent(i.children),
          };
        });
      }

      // If no parentId, add as root item
      if (!item.parentId) {
        return [...prevItems, item];
      }

      return addToParent(prevItems);
    });
  };
}
