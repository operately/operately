import React from "react";

import { Activity, ActivityContentGoalDiscussionCreation } from "@/api";
import { isContentEmpty, Link, Summary } from "turboui";
import type { ActivityHandler, FeedItemProps } from "../interfaces";
import { Trans } from "../i18n";
import i18n from "@/i18n";
import { activityAuthorName, goalLink } from "./../feedItemLinks";
import { useRichEditorHandlers } from "@/hooks/useRichEditorHandlers";

const GoalDiscussionCreation: ActivityHandler = {
  pageHtmlTitle(activity: Activity) {
    return discussionTitle(activity);
  },

  pagePath(paths, activity: Activity): string {
    const { discussion, goal } = content(activity);
    return discussion ? paths.goalDiscussionPath(discussion.id) : paths.goalPath(goal.id);
  },

  PageTitle({ activity }: { activity: Activity }) {
    return <>{discussionTitle(activity)}</>;
  },

  PageContent() {
    return <></>;
  },

  PageOptions() {
    return null;
  },

  FeedItemContent({ activity }: { activity: Activity }) {
    const { mentionedPersonLookup } = useRichEditorHandlers();

    const body = content(activity).discussion?.body;

    return (
      <div>
        {body && !isContentEmpty(body) && (
          <Summary content={body} characterCount={300} mentionedPersonLookup={mentionedPersonLookup} />
        )}
      </div>
    );
  },

  FeedItemTitle({ activity, page, paths }: FeedItemProps) {
    const link = <Link to={GoalDiscussionCreation.pagePath(paths, activity)}>{discussionTitle(activity)}</Link>;

    if (page === "goal") {
      return (
        <Trans
          i18nKey="{{author}} posted <discussion>{{title}}</discussion>"
          values={{ author: activityAuthorName(activity), title: discussionTitle(activity) }}
          components={{ discussion: link }}
        />
      );
    } else {
      const goal = content(activity).goal;
      return (
        <Trans
          i18nKey="{{author}} posted <discussion>{{title}}</discussion> on the <goal>{{goalName}}</goal> goal"
          values={{
            author: activityAuthorName(activity),
            title: discussionTitle(activity),
            goalName: goal.name,
          }}
          components={{ discussion: link, goal: goalLink(paths, goal) }}
        />
      );
    }
  },

  feedItemAlignment(_activity: Activity): "items-start" | "items-center" {
    return "items-center";
  },

  commentCount(activity: Activity): number {
    return content(activity).discussion?.commentsCount ?? 0;
  },

  hasComments(activity: Activity): boolean {
    return !!content(activity).discussion;
  },

  NotificationTitle({ activity }: { activity: Activity }) {
    return i18n.t("Posted: {{title}}", { title: discussionTitle(activity) });
  },

  NotificationLocation({ activity }: { activity: Activity }) {
    return content(activity).goal.name;
  },
};

function content(activity: Activity): ActivityContentGoalDiscussionCreation {
  return activity.content as ActivityContentGoalDiscussionCreation;
}

function discussionTitle(activity: Activity): string {
  const { discussion } = content(activity);
  return discussion?.title ?? i18n.t("a discussion");
}

export default GoalDiscussionCreation;
