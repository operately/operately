import type { ActivityContentDiscussionEditing } from "@/api";
import i18n from "@/i18n";
import type { Activity } from "@/models/activities";
import React from "react";
import { Link } from "turboui";

import { activityAuthorName } from "../feedItemLinks";
import type { ActivityHandler } from "../interfaces";

function content(activity: Activity) {
  return activity.content as ActivityContentDiscussionEditing;
}

const DiscussionEditing: ActivityHandler = {
  pagePath(paths, activity) {
    const { discussionId, project, goal, space } = content(activity);

    if (discussionId) {
      if (project) return paths.projectDiscussionPath(discussionId);
      if (goal) return paths.goalDiscussionPath(discussionId);
      return paths.discussionPath(discussionId);
    }

    if (project) return paths.projectPath(project.id);
    if (goal) return paths.goalPath(goal.id);
    return space ? paths.spaceDiscussionsPath(space.id) : paths.homePath();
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
    const { project, goal, space } = content(activity);
    return project?.name ?? goal?.name ?? space?.name ?? null;
  },

  commentCount() {
    return 0;
  },

  hasComments() {
    return false;
  },
};

export default DiscussionEditing;
