import Api, { Project, ProjectRetrospective } from "@/api";
import { useLoadedQuery } from "@/api/queryClient";
import * as Pages from "@/components/Pages";
import { assertPresent } from "@/utils/assertions";

export async function loader({ params }) {
  const queryInput = {
    projectId: params.projectID,
    includeProject: true,
  };
  const projectQueryInput = { id: params.projectID, includeSpace: true };

  await Promise.all([Api.projects.getRetrospectiveQuery(queryInput), Api.projects.getQuery(projectQueryInput)]);

  return { queryInput, projectQueryInput };
}

type LoaderResult = Awaited<ReturnType<typeof loader>>;

export function useLoadedData(): { retrospective: ProjectRetrospective; project: Project } {
  const { queryInput, projectQueryInput } = Pages.useLoadedData<LoaderResult>();
  const { data } = useLoadedQuery(Api.projects.getRetrospectiveQueryOptions(queryInput));
  const { data: projectData } = useLoadedQuery(Api.projects.getQueryOptions(projectQueryInput));

  if (!data?.retrospective) {
    throw new Error(`Retrospective data is unavailable for project "${queryInput.projectId}"`);
  }

  assertPresent(projectData, `Project data is unavailable for project "${projectQueryInput.id}"`);

  return { retrospective: data.retrospective, project: projectData.project };
}
