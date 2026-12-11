import type { ActivityContentDiscussionEditing, ActivityContentGoalDiscussionEditing } from "@/api";
import i18n from "@/i18n";
import type { Activity } from "@/models/activities";
import React from "react";
import { Link } from "turboui";

import { activityAuthorName } from "../feedItemLinks";
import type { ActivityHandler } from "../interfaces";

function content(activity: Activity) {
  return activity.content as ActivityContentDiscussionEditing | ActivityContentGoalDiscussionEditing;
}

function project(data: ReturnType<typeof content>) {
  return data.__typename === "activity_content_discussion_editing" ? data.project : undefined;
}

function goal(data: ReturnType<typeof content>) {
  return data.__typename === "activity_content_goal_discussion_editing" ? data.goal : undefined;
}

const DiscussionEditing: ActivityHandler = {
  pagePath(paths, activity) {
    const data = content(activity);
    const projectOwner = project(data);
    const goalOwner = goal(data);

    if (data.discussionId) {
      if (projectOwner) return paths.projectDiscussionPath(data.discussionId);
      if (goalOwner) return paths.goalDiscussionPath(data.discussionId);
      return paths.discussionPath(data.discussionId);
    }

    if (projectOwner) return paths.projectPath(projectOwner.id);
    if (goalOwner) return paths.goalPath(goalOwner.id);
    return data.space ? paths.spaceDiscussionsPath(data.space.id) : paths.homePath();
  },

  pageHtmlTitle(activity) {
    return content(activity).title ?? i18n.t("Edited the discussion");
  },

  PageTitle({ activity }) {
    return <>{DiscussionEditing.pageHtmlTitle(activity)}</>;
  },

  PageContent() {
    return <></>;
  },

  PageOptions() {
    return null;
  },

  FeedItemTitle({ activity, paths }) {
    const title = content(activity).title ?? i18n.t("a discussion");
    return (
      <Link to={DiscussionEditing.pagePath(paths, activity)}>
        {i18n.t('{{author}} edited the discussion "{{title}}"', { author: activityAuthorName(activity), title })}
      </Link>
    );
  },

  FeedItemContent() {
    return null;
  },

  feedItemAlignment() {
    return "items-start";
  },

  NotificationTitle({ activity }) {
    const { title } = content(activity);
    return title ? i18n.t("Edited: {{title}}", { title }) : i18n.t("Edited the discussion");
  },

  NotificationLocation({ activity }) {
    const data = content(activity);
    return project(data)?.name ?? goal(data)?.name ?? data.space?.name ?? null;
  },

  commentCount() {
    return 0;
  },

  hasComments() {
    return false;
  },
};

export default DiscussionEditing;
