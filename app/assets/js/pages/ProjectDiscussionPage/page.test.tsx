/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React from "react";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { DiscussionPage } from "turboui";
import "@/i18n";
import { renderHook } from "@/__tests__/renderHook";
import type { Discussion } from "@/api";
import { useRichTextHandlers } from "@/hooks/useRichTextHandlers";
import { useCommentSection } from "@/features/CommentSection/useCommentSection";
import { useOptimisticReactions } from "@/models/reactions/useOptimisticReactions";
import { invalidateProjectInteractionQueries } from "@/models/projects/projectInteractionQueries";
import { useCurrentSubscriptionsQueryAdapter } from "@/models/subscriptions/useCurrentSubscriptionsQueryAdapter";
import { Page } from "./page";

const mockLoadedData = jest.fn();
jest.mock("./loader", () => ({ useLoadedData: () => mockLoadedData(), useRefresh: () => jest.fn() }));
jest.mock("react-router", () => ({ useNavigate: () => jest.fn() }));
jest.mock("@/routes/paths", () => ({
  usePaths: () => ({
    projectDiscussionEditPath: (id: string) => `/discussions/${id}/edit`,
    projectPath: () => "/project",
    workMapPath: () => "/work-map",
    profilePath: () => "/author",
  }),
}));
jest.mock("@/routes/useCompanyLoaderData", () => ({ useCompanyLoaderData: () => ({}) }));
jest.mock("@/models/projects/projectDiscussionLifecycle", () => ({
  usePublishProjectDiscussion: () => ({}),
  useDiscardProjectDiscussion: () => ({}),
}));
jest.mock("@/models/projects/projectInteractionQueries", () => ({ invalidateProjectInteractionQueries: jest.fn() }));
jest.mock("@/models/notifications/notificationLifecycle", () => ({ useReadNotificationsOnLoad: jest.fn() }));
jest.mock("@/models/subscriptions/useCurrentSubscriptionsQueryAdapter", () => ({
  useCurrentSubscriptionsQueryAdapter: jest.fn(),
}));
jest.mock("@/hooks/useFormattedTimePreferences", () => ({ useFormattedTimePreferences: () => ({}) }));
jest.mock("@/hooks/useRichTextHandlers", () => ({ useRichTextHandlers: jest.fn() }));
jest.mock("@/features/CommentSection/useCommentSection", () => ({ useCommentSection: jest.fn() }));
jest.mock("@/models/reactions/useOptimisticReactions", () => ({ useOptimisticReactions: jest.fn() }));
jest.mock("turboui", () => ({ DiscussionPage: jest.fn(() => null), isContentEmpty: () => false }));

const discussion = {
  id: "discussion",
  author: { id: "another-author", fullName: "Another Author" },
  project: { id: "project", name: "Launch" },
  title: "Launch date",
  insertedAt: "2026-08-01T12:00:00Z",
  reactions: [{ __typename: "reaction", id: "reaction1", emoji: "👍", person: null }],
};

function renderPage(state: Discussion["state"], canEdit: boolean, canComment: boolean) {
  mockLoadedData.mockReturnValue({
    discussion: { ...discussion, state, permissions: { canEdit, canComment } },
    isCurrentUserSubscribed: true,
  });
  const client = new QueryClient();
  renderHook(() => null, {
    initialProps: undefined,
    wrapper: () => (
      <QueryClientProvider client={client}>
        <Page />
      </QueryClientProvider>
    ),
  });
  return client;
}

beforeEach(() => jest.clearAllMocks());

it.each([
  [true, true],
  [false, true],
  [false, false],
])("maps edit (%s) and comment (%s) permissions for a published project discussion", (canEdit, canComment) => {
  const client = renderPage("published", canEdit, canComment);
  const props = jest.mocked(DiscussionPage).mock.calls[0]?.[0];

  expect(props?.editLink).toBe(canEdit ? "/discussions/discussion/edit" : undefined);
  expect(useRichTextHandlers).toHaveBeenCalledWith(
    expect.objectContaining({
      taskList: { resourceType: "project_discussion", resourceId: discussion.id, field: "body", canEdit },
    }),
  );
  const entity = { id: discussion.id, type: "message" };
  const comments = jest.mocked(useCommentSection).mock.calls[0]?.[0];
  expect(comments).toMatchObject({
    entity,
    draftKeyPrefix: "project_discussion",
    mentionSearchScope: { type: "project", id: "project" },
    canComment,
  });
  const reactions = jest.mocked(useOptimisticReactions).mock.calls[0]?.[0];
  expect(reactions).toMatchObject({ entity, initialReactions: discussion.reactions });
  expect(props?.reactions?.canAddReaction).toBe(canComment);
  const context = expect.objectContaining({ projectId: "project", resourceId: discussion.id, resourceType: "message" });
  comments?.invalidateQueries(client, "none");
  expect(invalidateProjectInteractionQueries).toHaveBeenLastCalledWith(client, context, "none");
  const refresh = Promise.resolve();
  jest.mocked(invalidateProjectInteractionQueries).mockReturnValueOnce(refresh);
  expect(reactions?.onRefresh()).toBe(refresh);
  expect(invalidateProjectInteractionQueries).toHaveBeenLastCalledWith(client, context, "active");
});

it.each(["draft", "scheduled"] as const)("keeps published interactions off the %s page", (state) => {
  renderPage(state, true, true);
  expect(jest.mocked(DiscussionPage).mock.calls[0]?.[0].draft?.state).toBe(state);
  expect(useCommentSection).not.toHaveBeenCalled();
  expect(useOptimisticReactions).not.toHaveBeenCalled();
  expect(useCurrentSubscriptionsQueryAdapter).not.toHaveBeenCalled();
});
