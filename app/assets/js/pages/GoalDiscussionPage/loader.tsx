import Api from "@/api";
import { useLoadedQuery } from "@/api/queryClient";
import * as Pages from "@/components/Pages";

export async function loader({ params }) {
  const queryInput = { id: params.id };
  await Api.goals.getDiscussionQuery(queryInput);
  return { queryInput };
}

export function useLoadedData() {
  const { queryInput } = Pages.useLoadedData<Awaited<ReturnType<typeof loader>>>();
  const { data } = useLoadedQuery(Api.goals.getDiscussionQueryOptions(queryInput));

  const discussion = data?.discussion;
  if (!discussion?.goal) throw new Error(`Goal discussion is unavailable for "${queryInput.id}"`);

  return { discussion, goal: discussion.goal };
}
