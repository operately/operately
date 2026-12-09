/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React, { act } from "react";
import { createRoot, type Root } from "react-dom/client";
import { MemoryRouter } from "react-router";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import axios from "axios";
import Api, { type Comment, type CommentThread, type Goal, type Person } from "@/api";
import { useMe } from "@/contexts/CurrentCompanyContext";
import page from ".";
import { useLoadedData } from "./loader";

jest.mock("axios");
jest.mock("@/api/socket", () => ({ useSubscription: jest.fn() }));
jest.mock("@/components/Pages", () => ({
  Page: ({ children }: { children: React.ReactNode }) => <main>{children}</main>,
}));
jest.mock("@/contexts/CurrentCompanyContext", () => ({
  useMe: jest.fn(),
  useMentionedPersonLookupFn: () => async () => null,
}));
jest.mock("./loader", () => ({ loader: jest.fn(), useLoadedData: jest.fn(), useRefresh: () => async () => {} }));
jest.mock("react-router", () => ({
  ...jest.requireActual("react-router"),
  useRouteLoaderData: () => ({ companyId: "company-1" }),
}));

const reviewer: Person = {
  __typename: "person",
  id: "reviewer-1",
  fullName: "Goal Reviewer",
  title: "Reviewer",
  email: "reviewer@example.com",
  avatarUrl: null,
  type: "employee",
};
const goal: Goal = {
  __typename: "goal",
  id: "goal-1",
  name: "Improve onboarding",
  status: "achieved",
  isClosed: true,
  reviewer,
};
const thread: CommentThread = {
  __typename: "comment_thread",
  id: "thread-1",
  insertedAt: "2026-12-08T12:00:00Z",
  title: null,
  message: null,
  reactions: [],
  acknowledgedAt: null,
  potentialSubscribers: [],
  subscriptionList: {
    __typename: "subscription_list",
    id: "subscriptions-1",
    parentType: "comment_thread",
    sendToEveryone: false,
    subscriptions: [],
  },
};

let root: Root;
let container: HTMLDivElement;
let client: QueryClient;
let loaded: ReturnType<typeof useLoadedData>;

const originalObserver = globalThis.IntersectionObserver;

beforeEach(() => {
  (globalThis as { IS_REACT_ACT_ENVIRONMENT?: boolean }).IS_REACT_ACT_ENVIRONMENT = true;
  globalThis.IntersectionObserver = jest.fn(() => ({
    observe: jest.fn(),
    disconnect: jest.fn(),
  })) as unknown as typeof IntersectionObserver;
  jest.clearAllMocks();
  window.history.replaceState({}, "", "/company-1/goal-activities/closing-1");
  container = document.createElement("div");
  root = createRoot(container);
  client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  Api.default.setBasePath("/api/v2");
  jest.mocked(axios.get).mockResolvedValue({ data: { comments: [] } });
  jest.mocked(axios.post).mockResolvedValue({ data: {} });
  jest.mocked(useMe).mockReturnValue(reviewer);
  loaded = {
    goal,
    activity: {
      __typename: "activity",
      id: "closing-1",
      action: "goal_closing",
      insertedAt: thread.insertedAt,
      author: { ...reviewer, id: "champion-1", fullName: "Goal Champion" },
      content: { __typename: "activity_content_goal_closing", goal, successStatus: "achieved" },
      commentThread: null,
      notifications: [],
      permissions: {
        __typename: "activity_permissions",
        canView: true,
        canCommentOnThread: true,
        canAcknowledge: true,
      },
    },
    isCurrentUserSubscribed: false,
  };
  jest.mocked(useLoadedData).mockReturnValue(loaded);
});

afterEach(async () => {
  await act(async () => root.unmount());
  client.clear();
  globalThis.IntersectionObserver = originalObserver;
});

function renderPage() {
  return act(async () => {
    root.render(
      <QueryClientProvider client={client}>
        <MemoryRouter>
          <page.Page />
        </MemoryRouter>
      </QueryClientProvider>,
    );
  });
}

const byTestId = (id: string) => container.querySelector(`[data-test-id="${id}"]`);
const addReaction = () => container.querySelector('[aria-label="Add Reaction"]');

it.each(["", "?acknowledge=true"])("renders the closure without a thread at search %j", async (search) => {
  window.history.replaceState({}, "", window.location.pathname + search);
  await renderPage();

  expect(byTestId("goal-activity-title")?.textContent?.trim()).toBeTruthy();
  expect(byTestId("goal-closure-status-achieved")?.textContent?.trim()).toBeTruthy();
  expect(container.querySelector('a[href="/company-1/goals/goal-1"]')?.textContent).toBe(goal.name);
  expect(container.textContent).not.toContain("Not yet acknowledged");
  expect(container.textContent).not.toContain("·");
  expect(byTestId("acknowledge-retrospective")).toBeNull();
  expect(byTestId("add-comment")).toBeNull();
  expect(addReaction()).toBeNull();
  expect(byTestId("subscribe")).toBeNull();
  expect(axios.post).not.toHaveBeenCalled();
});

it("updates discussion controls as the thread and reactions become available", async () => {
  await renderPage();

  loaded.activity.commentThread = thread;
  await renderPage();
  expect(byTestId("add-comment")).not.toBeNull();
  expect(addReaction()).not.toBeNull();
  expect(byTestId("subscribe")).not.toBeNull();
  expect(byTestId("acknowledge-retrospective")).not.toBeNull();

  loaded.activity.commentThread = { ...thread, reactions: null };
  await renderPage();
  expect(byTestId("add-comment")).not.toBeNull();
  expect(addReaction()).toBeNull();

  loaded.activity.commentThread = null;
  await renderPage();
  expect(byTestId("add-comment")).toBeNull();
  expect(byTestId("acknowledge-retrospective")).toBeNull();
});

it("shows existing discussion content in read-only mode when comment permission is unset", async () => {
  const comment: Comment = {
    __typename: "comment",
    id: "comment-1",
    insertedAt: thread.insertedAt,
    author: reviewer,
    content: JSON.stringify({
      type: "doc",
      content: [{ type: "paragraph", content: [{ type: "text", text: "Well done" }] }],
    }),
  };
  client.setQueryData(Api.comments.listQueryKey({ entityId: thread.id, entityType: "comment_thread" }), {
    comments: [comment],
  });
  jest.mocked(axios.get).mockResolvedValue({ data: { comments: [comment] } });
  loaded.activity.commentThread = {
    ...thread,
    reactions: [{ __typename: "reaction", id: "reaction-1", person: reviewer, emoji: "🎉" }],
  };
  loaded.activity.permissions = { __typename: "activity_permissions", canView: true };
  await renderPage();

  expect(byTestId("comment-comment-1")).not.toBeNull();
  expect(byTestId("reaction-🎉-reaction-1")).not.toBeNull();
  expect(byTestId("add-comment")).toBeNull();
  expect(addReaction()).toBeNull();

  loaded.activity.permissions = null;
  await renderPage();
  expect(byTestId("comment-comment-1")).toBeNull();
  expect(byTestId("reaction-🎉-reaction-1")).toBeNull();
});
