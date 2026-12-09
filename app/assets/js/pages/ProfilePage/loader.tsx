import Api from "@/api";
import { queryClient, useLoadedQuery } from "@/api/queryClient";
import * as Pages from "@/components/Pages";
import { prefetchPersonWithFallback } from "@/models/people/prefetchPersonWithFallback";
import { Paths, compareIds } from "@/routes/paths";
import axios from "axios";
import { replace } from "react-router";

export async function loader({ params, request }) {
  const personInput = {
    id: params.id,
    includeManager: true,
    includeReports: true,
    includePeers: true,
    includePermissions: true,
  };

  const workMapInput = { championId: params.id, contributorId: params.id, includeReviewer: true, includeTasks: true };
  const reviewerWorkMapInput = { reviewerId: params.id, includeReviewer: true };

  const [meInput, { workMap }] = await Promise.all([
    prefetchPersonWithFallback(personInput),
    Api.companies.getFlatWorkMapQuery(workMapInput),
    Api.companies.getFlatWorkMapQuery(reviewerWorkMapInput),
    Api.people.getTaskOrderingQuery({}),
  ]);

  const searchParams = new URL(request.url).searchParams;
  const taskId = searchParams.get("taskId");
  const tab = searchParams.get("tab") || "tasks";

  if (tab === "tasks" && taskId && !workMap.some((item) => compareIds(item.id, taskId))) {
    const paths = new Paths({ companyId: params.companyId });
    const taskPath = await completedTaskPath(paths, taskId);
    if (taskPath) return replace(taskPath);
  }

  return { personInput, meInput, workMapInput, reviewerWorkMapInput };
}

async function completedTaskPath(paths: Paths, taskId: string): Promise<string | null> {
  const result = await queryClient.fetchQuery(Api.tasks.getQueryOptions({ id: taskId })).catch((error: unknown) => {
    const status = axios.isAxiosError(error) ? error.response?.status : undefined;
    if (status === 400 || status === 403 || status === 404) return null;
    throw error;
  });

  const task = result?.task;
  if (!task || (!task.closedAt && !task.status?.closed)) return null;

  if (task.type === "project") return paths.taskPath(task.id);
  if (task.spaceId && task.boardId) return paths.spaceKanbanPath(task.spaceId, task.boardId, { taskId: task.id });
  return null;
}

type LoaderResult = Exclude<Awaited<ReturnType<typeof loader>>, Response>;

export function useLoadedData() {
  const { personInput, meInput, workMapInput, reviewerWorkMapInput } = Pages.useLoadedData<LoaderResult>();
  const { data: personData } = useLoadedQuery({
    ...Api.people.getQueryOptions(personInput),
    enabled: meInput === null,
  });
  const { data: meData } = useLoadedQuery({
    ...Api.people.getMeQueryOptions(meInput ?? {}),
    enabled: meInput !== null,
  });
  const { data: workMapData } = useLoadedQuery(Api.companies.getFlatWorkMapQueryOptions(workMapInput));
  const { data: reviewerWorkMapData } = useLoadedQuery(Api.companies.getFlatWorkMapQueryOptions(reviewerWorkMapInput));
  const { data: taskOrderingData } = useLoadedQuery(Api.people.getTaskOrderingQueryOptions({}));
  const person = meInput === null ? personData?.person : meData?.me;

  if (!person?.id || !compareIds(person.id, personInput.id)) throw new Error("Profile data is unavailable");
  if (!workMapData?.workMap || !reviewerWorkMapData?.workMap) throw new Error("Profile work map data is unavailable");

  return {
    person,
    workMap: workMapData.workMap,
    reviewerWorkMap: reviewerWorkMapData.workMap,
    taskOrdering: taskOrderingData?.taskIds ?? [],
  };
}
