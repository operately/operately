import type { WorkMapItemType, WorkMapItemState } from "@/api";

interface WorkMapV2Filters {
  workTypes: WorkMapItemType[];
  lifecycle: WorkMapItemState[];
}

const workTypes = ["goal", "project"] as const;
const lifecycleStates = ["active", "paused", "closed"] as const;

export function readFilters(search: URLSearchParams): WorkMapV2Filters {
  const tab = search.get("tab");
  const types = search.has("workType")
    ? workTypes.filter((type) => search.getAll("workType").includes(type))
    : workTypes.filter((type) => tab === type + "s");

  const selected = search.getAll("lifecycle");
  const lifecycle = lifecycleStates.filter((state) => selected.includes(state));

  if (!lifecycle.length && !selected.includes("all")) {
    lifecycle.push(tab === "completed" ? "closed" : tab === "paused" ? "paused" : "active");
  }

  return { workTypes: types, lifecycle };
}
