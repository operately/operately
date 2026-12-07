import type { WorkMap } from "../components";
import type { TaskPage } from "../../TaskPage";

export function getTaskParent(item: WorkMap.Item): TaskPage.Parent | undefined {
  if (item.project) return { name: item.project.name, path: item.projectPath };
  if (item.space) return { name: item.space.name, path: item.spacePath };
  return undefined;
}
