import Api from "@/api";
import { QueryClient, useMutation, useQueryClient } from "@tanstack/react-query";
import { invalidateGoalPageQueries, invalidateGoalResourceQueries } from "./goalPageQueries";

export async function invalidateGoalDiscussionQueries(
  client: QueryClient,
  goalId: string,
  discussionId?: string,
  detailRefetch: "active" | "none" = "active",
) {
  await Promise.all([
    invalidateGoalPageQueries(client, goalId),
    discussionId &&
      invalidateGoalResourceQueries(client, Api.goals.getDiscussionQueryKeyPrefix(), "id", discussionId, detailRefetch),
    client.invalidateQueries({ queryKey: Api.companies.listActivitiesQueryKeyPrefix() }),
  ]);
}

export function useCreateGoalDiscussion() {
  const client = useQueryClient();
  return useMutation({
    ...Api.goals.createDiscussionMutationOptions(),
    onSuccess: (_result, { goalId }) => invalidateGoalDiscussionQueries(client, goalId),
  });
}

export function useEditGoalDiscussion(goalId: string) {
  const client = useQueryClient();
  return useMutation({
    ...Api.goals.updateDiscussionMutationOptions(),
    onMutate: () => ({ goalId }),
    onSuccess: (_result, { discussionId }, context: { goalId: string }) =>
      invalidateGoalDiscussionQueries(client, context.goalId, discussionId),
  });
}

export function usePublishGoalDiscussion(goalId: string) {
  const client = useQueryClient();
  return useMutation({
    ...Api.goals.publishDiscussionMutationOptions(),
    onSuccess: (_result, { id }) => invalidateGoalDiscussionQueries(client, goalId, id),
  });
}

export function useDiscardGoalDiscussion(goalId: string) {
  const client = useQueryClient();
  return useMutation({
    ...Api.goals.discardDiscussionMutationOptions(),
    onSuccess: (_result, { id }) => invalidateGoalDiscussionQueries(client, goalId, id, "none"),
  });
}
