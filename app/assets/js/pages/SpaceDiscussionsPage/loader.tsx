import Api, { type SpacesListDiscussionsInput, type SpacesListDiscussionsResult } from "@/api";
import { queryClient, useLoadedQuery } from "@/api/queryClient";
import * as Pages from "@/components/Pages";
import {
  captureCompanyQueryContext,
  type CompanyQueryContext,
  isCurrentContext,
  scopeCompanyQuery,
} from "@/models/companies/companyQueryContext";
import { infiniteQueryOptions, useInfiniteQuery } from "@tanstack/react-query";
import { useMemo } from "react";

function discussionPages(input: SpacesListDiscussionsInput, context: CompanyQueryContext) {
  const scoped = scopeCompanyQuery(Api.spaces.listDiscussionsQueryOptions(input), context);

  return infiniteQueryOptions({
    queryKey: [...scoped.queryKey, "infinite"] as const,
    enabled: scoped.enabled,
    queryFn: ({ queryKey: [, basePath, headers, path, input], pageParam }): Promise<SpacesListDiscussionsResult> =>
      Api.default.queryRequest(path, pageParam ? { ...input, cursor: pageParam } : input, basePath, headers),
    initialPageParam: null as string | null,
    getNextPageParam: (page) => page.nextCursor,
  });
}

export async function loader({ params }) {
  const context = captureCompanyQueryContext();
  const spaceInput = { id: params.id, includePermissions: true };
  const discussionsInput = {
    spaceId: params.id,
    includeAuthor: true,
    includeMyDrafts: true,
    includeCommentsCount: true,
    paginate: true,
  };
  await Promise.all([
    Api.spaces.getQuery(spaceInput),
    queryClient.infiniteQuery({ ...discussionPages(discussionsInput, context), staleTime: Infinity, pages: 1 }),
  ]);

  return { spaceInput, discussionsInput, context };
}

export function useLoadedData() {
  const { spaceInput, discussionsInput, context } = Pages.useLoadedData<Awaited<ReturnType<typeof loader>>>();
  const { data: spaceData } = useLoadedQuery(scopeCompanyQuery(Api.spaces.getQueryOptions(spaceInput), context));
  const query = useInfiniteQuery({
    ...discussionPages(discussionsInput, context),
    refetchOnMount: (query) => query.state.isInvalidated,
    retryOnMount: false,
    throwOnError: (_error, query) => query.state.data === undefined,
  });
  const pages = query.data?.pages;
  const discussions = useMemo(() => pages?.flatMap((page) => page.discussions), [pages]);

  if (!spaceData?.space?.id) throw new Error(`Space data is unavailable for space "${spaceInput.id}"`);
  if (!pages?.[0]?.discussions || !discussions)
    throw new Error(`Discussions are unavailable for space "${spaceInput.id}"`);

  return {
    space: spaceData.space,
    discussions,
    myDrafts: pages[0].myDrafts ?? [],
    pagination: {
      observationKey: `${spaceInput.id}:${pages.length}:${pages.at(-1)?.nextCursor}`,
      hasNextPage: query.hasNextPage,
      isFetching: query.isFetching,
      isFetchingNextPage: query.isFetchingNextPage,
      hasError: query.isFetchNextPageError,
      onLoadMore: () => isCurrentContext(context) && query.fetchNextPage({ cancelRefetch: false }),
    },
  };
}
