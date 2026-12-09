/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React, { act } from "react";
import { createRoot, type Root } from "react-dom/client";
import { createMemoryRouter, RouterProvider } from "react-router";
import { QueryClientProvider } from "@tanstack/react-query";
import axios from "axios";

import Api, { type Activity, type CommentThread, type Goal, type Person } from "@/api";
import { queryClient } from "@/api/queryClient";
import { useSubscription } from "@/api/socket";
import { useMe } from "@/contexts/CurrentCompanyContext";
import GoalActivityPage from "./index";
import { loader } from "./loader";

jest.mock("axios");
jest.mock("@/api/socket", () => ({ useSubscription: jest.fn() }));
jest.mock("@/contexts/CurrentCompanyContext", () => ({
  useMe: jest.fn(),
  useMentionedPersonLookupFn: () => async () => null,
}));

const insertedAt = "2026-12-09T01:47:33Z";
const champion: Person = {
  __typename: "person",
  id: "champion",
  fullName: "Jane Doe",
  title: "Engineer",
  avatarUrl: null,
  email: "jane@example.com",
  type: "human",
};
const goal: Goal = { __typename: "goal", id: "goal-1", name: "Launch the website", status: "achieved", champion };
const permissions = { __typename: "activity_permissions", canAcknowledge: true, canCommentOnThread: true } as const;
const goalClosing: Activity = {
  __typename: "activity",
  id: "activity-1",
  action: "goal_closing",
  insertedAt,
  author: champion,
  content: { __typename: "activity_content_goal_closing", successStatus: "achieved", goal },
  notifications: [],
  permissions,
};
const thread: CommentThread = {
  __typename: "comment_thread",
  id: "thread-1",
  insertedAt,
  title: null,
  message: null,
  potentialSubscribers: [],
  subscriptionList: {
    __typename: "subscription_list",
    id: "subscriptions-1",
    parentType: "comment_thread",
    sendToEveryone: false,
    subscriptions: [],
  },
};

let container: HTMLDivElement;
let root: Root;

beforeAll(() => {
  Object.defineProperty(window, "IntersectionObserver", {
    configurable: true,
    value: jest.fn(() => ({ observe: jest.fn(), disconnect: jest.fn() })),
  });
});

beforeEach(() => {
  (globalThis as { IS_REACT_ACT_ENVIRONMENT?: boolean }).IS_REACT_ACT_ENVIRONMENT = true;
  jest.clearAllMocks();
  jest.mocked(useMe).mockReturnValue(champion);
  Api.default.setBasePath("/api/v2");
  Api.default.setHeaders({ "x-company-id": "company-1" });
  container = document.createElement("div");
  root = createRoot(container);
});

afterEach(async () => {
  await act(async () => root.unmount());
  queryClient.clear();
  window.history.replaceState({}, "", "/");
});

async function visit(activity: Activity, search = "") {
  jest.mocked(axios.get).mockImplementation(async (url) => {
    switch (url) {
      case "/api/v2/companies/get_activity":
        return { data: { activity } };
      case "/api/v2/goals/get":
        return { data: { goal } };
      case "/api/v2/notifications/is_subscribed":
        return { data: { subscribed: false } };
      case "/api/v2/comments/list":
        return {
          data: {
            comments: [
              {
                __typename: "comment",
                id: "closing-comment",
                insertedAt,
                author: champion,
                content: JSON.stringify({
                  type: "doc",
                  content: [{ type: "paragraph", content: [{ type: "text", text: "Thanks for the update." }] }],
                }),
              },
            ],
          },
        };
      default:
        throw new Error(`Unexpected request to ${url}`);
    }
  });
  const location = `/company-1/goal-activities/${activity.id}${search}`;
  window.history.replaceState({}, "", location);
  const inputs = await loader({ params: { id: activity.id } });
  const router = createMemoryRouter(
    [
      {
        id: "companyRoot",
        path: "/:companyId",
        children: [{ id: "goalActivity", path: "goal-activities/:id", Component: GoalActivityPage.Page }],
      },
    ],
    {
      initialEntries: [location],
      hydrationData: { loaderData: { companyRoot: { companyId: "company-1" }, goalActivity: inputs } },
    },
  );

  await act(async () =>
    root.render(
      <QueryClientProvider client={queryClient}>
        <RouterProvider router={router} />
      </QueryClientProvider>,
    ),
  );

  return async (updatedActivity: Activity) => {
    await act(async () => {
      queryClient.setQueryData(Api.companies.getActivityQueryKey(inputs.activityInput), { activity: updatedActivity });
      // Let TanStack Query notify the mounted page about the cache update.
      await new Promise((resolve) => setTimeout(resolve, 0));
    });
  };
}

function control(testId: string) {
  return container.querySelector(`[data-test-id="${testId}"]`);
}

function addThreadReaction() {
  const comment = control("comment-closing-comment");
  const buttons = container.querySelectorAll('[data-test-id="add-reaction"]');
  return Array.from(buttons).find((button) => !comment?.contains(button)) ?? null;
}

function expectActivityDetails() {
  expect(control("goal-activity-title")?.textContent?.trim()).toBeTruthy();
  expect(control("goal-closing-status-achieved")).not.toBeNull();
  expect(container.querySelector('a[href="/company-1/goals/goal-1"]')?.textContent).toBe(goal.name);
}

it.each(["", "?acknowledge=true"])("keeps a threadless goal closing readable with URL search %j", async (search) => {
  await visit(goalClosing, search);

  expectActivityDetails();
  expect(control("goal-activity-acknowledgement-status")).toBeNull();
  expect(control("acknowledge-retrospective")).toBeNull();
  expect(control("add-comment")).toBeNull();
  expect(addThreadReaction()).toBeNull();
  expect(control("subscribe")).toBeNull();
  expect(jest.mocked(axios.get).mock.calls.map(([url]) => url)).toEqual([
    "/api/v2/companies/get_activity",
    "/api/v2/goals/get",
  ]);
  expect(axios.post).not.toHaveBeenCalled();
  expect(useSubscription).not.toHaveBeenCalled();
});

it("shows discussion controls when their data and permissions become available", async () => {
  const activity = { ...goalClosing, commentThread: thread };
  const updateActivity = await visit(activity);

  await act(async () => new Promise((resolve) => setTimeout(resolve, 0)));
  expect(control("goal-activity-acknowledgement-status")).not.toBeNull();
  expect(control("comment-closing-comment")).not.toBeNull();
  expect(control("add-comment")).not.toBeNull();
  expect(addThreadReaction()).toBeNull();
  expect(control("subscribe")).not.toBeNull();
  expect(axios.get).toHaveBeenCalledWith(
    "/api/v2/comments/list",
    expect.objectContaining({ params: { entity_id: thread.id, entity_type: "comment_thread" } }),
  );

  const withReactions = { ...activity, commentThread: { ...thread, reactions: [] } };
  await updateActivity(withReactions);
  expect(control("add-comment")).not.toBeNull();
  expect(addThreadReaction()).not.toBeNull();

  const withExistingReaction: Activity = {
    ...activity,
    commentThread: {
      ...thread,
      reactions: [{ __typename: "reaction", id: "reaction-1", emoji: "👍", person: champion }],
    },
  };
  await updateActivity({ ...withExistingReaction, permissions: { ...permissions, canCommentOnThread: false } });
  expect(control("comment-closing-comment")).not.toBeNull();
  expect(control("reaction-👍-reaction-1")).not.toBeNull();
  expect(control("add-comment")).toBeNull();
  expect(addThreadReaction()).toBeNull();

  await updateActivity({
    ...withExistingReaction,
    permissions: { __typename: "activity_permissions", canAcknowledge: true },
  });
  expectActivityDetails();
  expect(control("comment-closing-comment")).toBeNull();
  expect(control("reaction-👍-reaction-1")).toBeNull();
  expect(control("add-comment")).toBeNull();
  expect(addThreadReaction()).toBeNull();
  expect(control("subscribe")).not.toBeNull();
});
