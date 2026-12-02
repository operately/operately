import Api from "@/api";
import { QueryClient, useMutation, useQueryClient } from "@tanstack/react-query";

export async function invalidateProjectDiscussionQueries(
  queryClient: QueryClient,
  detailRefetch: "active" | "none" = "active",
): Promise<void> {
  await Promise.all([
    queryClient.invalidateQueries({ queryKey: Api.projects.countChildrenQueryKeyPrefix() }),
    queryClient.invalidateQueries({ queryKey: Api.projects.getDiscussionQueryKeyPrefix(), refetchType: detailRefetch }),
    queryClient.invalidateQueries({ queryKey: Api.projects.listDiscussionsQueryKeyPrefix() }),
    queryClient.invalidateQueries({ queryKey: Api.companies.listActivitiesQueryKeyPrefix() }),
    queryClient.invalidateQueries({ queryKey: Api.projects.getQueryKeyPrefix() }),
  ]);
}

export function useCreateProjectDiscussion() {
  const queryClient = useQueryClient();

  return useMutation({
    ...Api.projects.createDiscussionMutationOptions(),
    onSuccess: () => invalidateProjectDiscussionQueries(queryClient),
  });
}

export function useUpdateProjectDiscussion() {
  const queryClient = useQueryClient();

  return useMutation({
    ...Api.projects.updateDiscussionMutationOptions(),
    onSuccess: () => invalidateProjectDiscussionQueries(queryClient),
  });
}

export function usePublishProjectDiscussion() {
  const queryClient = useQueryClient();
  return useMutation({
    ...Api.projects.publishDiscussionMutationOptions(),
    onSuccess: () => invalidateProjectDiscussionQueries(queryClient),
  });
}

export function useDiscardProjectDiscussion() {
  const queryClient = useQueryClient();
  return useMutation({
    ...Api.projects.discardDiscussionMutationOptions(),
    onSuccess: () => invalidateProjectDiscussionQueries(queryClient, "none"),
  });
}
