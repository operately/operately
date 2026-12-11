import type { Activity, ActivityContentDiscussionEditing, Goal } from "@/api";
import { Paths } from "@/routes/paths";
import React from "react";
import { renderToStaticMarkup } from "react-dom/server";

import ActivityHandler, { DISPLAYED_IN_FEED } from "..";

jest.mock("turboui", () => ({
  ...jest.requireActual("turboui"),
  Link: ({ to, children }: { to: string; children: React.ReactNode }) => <a href={to}>{children}</a>,
}));

const paths = new Paths({ companyId: "acme" });
const spaceEdit: ActivityContentDiscussionEditing = {
  __typename: "activity_content_discussion_editing",
  discussionId: "discussion",
};
const goal: Goal = { __typename: "goal", id: "goal", name: "Launch the website", status: "on_track" };

const cases: { scenario: string; content: ActivityContentDiscussionEditing; href: string }[] = [
  { scenario: "space discussion edit", content: spaceEdit, href: "/acme/discussions/discussion" },
  {
    scenario: "project discussion edit",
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
    scenario: "goal discussion edit",
    content: { ...spaceEdit, goal },
    href: "/acme/goal-discussions/discussion",
  },
  {
    scenario: "goal edit without a discussion",
    content: { ...spaceEdit, discussionId: null, goal },
    href: "/acme/goals/goal",
  },
];

it.each(cases)("shows a $scenario in the feed and links to the right page", ({ content, href }) => {
  const activity: Activity = {
    __typename: "activity",
    id: "edit",
    action: "discussion_editing",
    insertedAt: "2026-12-11T15:00:00Z",
    content,
  };

  const title = renderToStaticMarkup(
    <ActivityHandler.FeedItemTitle paths={paths} activity={activity} page="company" />,
  );
  expect(title).toContain(`href="${href}"`);
  expect(DISPLAYED_IN_FEED).toContain(activity.action);
});
