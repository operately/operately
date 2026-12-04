import React from "react";
import { renderToStaticMarkup } from "react-dom/server";
import type { Activity } from "@/models/activities";
import { Paths } from "@/routes/paths";
import Handler from ".";

jest.mock("turboui", () => ({
  ...jest.requireActual("turboui"),
  Link: ({ to, children }: { to: string; children: React.ReactNode }) => <a href={to}>{children}</a>,
}));

it("keeps the reply and goal links in the company feed after the goal's former space is deleted", () => {
  const paths = new Paths({ companyId: "company-1" });
  const activity = {
    author: { fullName: "Jo Smith" },
    content: {
      __typename: "activity_content_discussion_comment_submitted",
      goal: { id: "goal-1", name: "Retention" },
      discussion: { id: "discussion-1", title: "Next steps" },
      comment: { id: "reply-1" },
      space: null,
    },
  } as Activity;

  const title = renderToStaticMarkup(<Handler.FeedItemTitle activity={activity} page="company" paths={paths} />);
  expect(title).toContain(`href="${paths.goalDiscussionPath("discussion-1")}#reply-1"`);
  expect(title).toContain(`href="${paths.goalPath("goal-1")}"`);
});
