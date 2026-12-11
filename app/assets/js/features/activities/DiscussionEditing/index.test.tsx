import type { Activity, ActivityContentDiscussionEditing, ActivityContentGoalDiscussionEditing } from "@/api";
import { Paths } from "@/routes/paths";
import React from "react";
import { renderToStaticMarkup } from "react-dom/server";

import ActivityHandler, { DISPLAYED_IN_FEED } from "..";

jest.mock("turboui", () => ({
  ...jest.requireActual("turboui"),
  Link: ({ to, children }: { to: string; children: React.ReactNode }) => <a href={to}>{children}</a>,
}));

type EditContent = ActivityContentDiscussionEditing | ActivityContentGoalDiscussionEditing;

const paths = new Paths({ companyId: "acme" });
const spaceEdit: ActivityContentDiscussionEditing = {
  __typename: "activity_content_discussion_editing",
  discussionId: "discussion",
};

const cases: { owner: string; content: EditContent; href: string }[] = [
  { owner: "space", content: spaceEdit, href: "/acme/discussions/discussion" },
  {
    owner: "project",
    content: {
      ...spaceEdit,
      project: {
        __typename: "project",
        id: "project",
        name: "New website",
        status: "active",
        successStatus: "achieved",
        goalId: null,
        spaceId: "space",
      },
    },
    href: "/acme/project-discussions/discussion",
  },
  {
    owner: "goal",
    content: {
      __typename: "activity_content_goal_discussion_editing",
      discussionId: "discussion",
      goal: { __typename: "goal", id: "goal", name: "Launch the website", status: "on_track" },
    },
    href: "/acme/goal-discussions/discussion",
  },
];

it.each(cases)("includes a $owner discussion edit in the feed and links to the discussion", ({ content, href }) => {
  const activity: Activity = {
    __typename: "activity",
    id: "edit",
    action:
      content.__typename === "activity_content_goal_discussion_editing"
        ? "goal_discussion_editing"
        : "discussion_editing",
    insertedAt: "2026-12-11T15:00:00Z",
    content,
  };

  const title = renderToStaticMarkup(
    <ActivityHandler.FeedItemTitle paths={paths} activity={activity} page="company" />,
  );
  expect(title).toContain(`href="${href}"`);
  expect(DISPLAYED_IN_FEED).toContain(activity.action);
});
