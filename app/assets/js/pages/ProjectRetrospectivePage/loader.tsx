import { invalidateProjectRetrospectivePageQueries } from "@/models/projects/projectPageQueries";
import Api, { Project, ProjectRetrospective } from "@/api";
import { useLoadedQuery } from "@/api/queryClient";
import * as Pages from "@/components/Pages";
import { assertPresent } from "@/utils/assertions";
import { useQueryClient } from "@tanstack/react-query";

export async function loader({ params }) {
  const queryInput = {
    projectId: params.projectID,
    includeAuthor: true,
    includeProject: true,
    includeClosedAt: true,
    includePermissions: true,
    includeReactions: true,
    includePotentialSubscribers: true,
    includeSubscriptionsList: true,
    includeUnreadNotifications: true,
  };
  const projectQueryInput = { id: params.projectID, includeSpace: true };

  const [{ retrospective }] = await Promise.all([
    Api.projects.getRetrospectiveQuery(queryInput),
    Api.projects.getQuery(projectQueryInput),
  ]);

  if (!retrospective?.id) {
    throw new Error(`Retrospective data is unavailable for project "${queryInput.projectId}"`);
  }

  const subscriptionInput = {
    resourceId: retrospective.id,
    resourceType: "project_retrospective" as const,
  };

  await Api.notifications.isSubscribedQuery(subscriptionInput);

  return { queryInput, projectQueryInput, subscriptionInput };
}

type LoaderResult = Awaited<ReturnType<typeof loader>>;

export function useLoadedData(): {
  retrospective: ProjectRetrospective;
  project: Project;
  isCurrentUserSubscribed: boolean;
} {
  const { queryInput, projectQueryInput, subscriptionInput } = Pages.useLoadedData<LoaderResult>();
  const { data } = useLoadedQuery(Api.projects.getRetrospectiveQueryOptions(queryInput));
  const { data: projectData } = useLoadedQuery(Api.projects.getQueryOptions(projectQueryInput));
  const { data: subscription } = useLoadedQuery(Api.notifications.isSubscribedQueryOptions(subscriptionInput));

  if (!data?.retrospective) {
    throw new Error(`Retrospective data is unavailable for project "${queryInput.projectId}"`);
  }

  if (!subscription) {
    throw new Error(`Subscription status is unavailable for retrospective "${subscriptionInput.resourceId}"`);
  }

  assertPresent(projectData, `Project data is unavailable for project "${projectQueryInput.id}"`);

  return {
    retrospective: data.retrospective,
    project: projectData.project,
    isCurrentUserSubscribed: subscription.subscribed,
  };
}

export function useRefresh() {
  const queryClient = useQueryClient();
  const { queryInput, subscriptionInput } = Pages.useLoadedData<LoaderResult>();

  return () => invalidateProjectRetrospectivePageQueries(queryClient, { queryInput, subscriptionInput });
}
