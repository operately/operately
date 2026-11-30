import React from "react";

import { Activity, ActivityContentProjectDiscussionSubmitted } from "@/api";
import { isContentEmpty, Link, Summary } from "turboui";
import type { ActivityHandler, FeedItemProps } from "../interfaces";
import { Trans } from "../i18n";
import i18n from "@/i18n";
import { activityAuthorName, projectLink } from "./../feedItemLinks";
import { useRichEditorHandlers } from "@/hooks/useRichEditorHandlers";

const ProjectDiscussionSubmitted: ActivityHandler = {
  pageHtmlTitle(activity: Activity) {
    return discussionTitle(activity);
  },

  pagePath(paths, activity: Activity): string {
    const { discussion, project } = content(activity);
    return discussion ? paths.projectDiscussionPath(discussion.id) : paths.projectPath(project.id);
  },

  PageTitle({ activity }: { activity: Activity }) {
    return <>{discussionTitle(activity)}</>;
  },

  PageContent(_props: { activity: Activity }) {
    throw "not implemented";
  },

  PageOptions(_props: { activity: Activity }) {
    throw "not implemented";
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
    const link = <Link to={ProjectDiscussionSubmitted.pagePath(paths, activity)}>{discussionTitle(activity)}</Link>;

    if (page === "project") {
      return (
        <Trans
          i18nKey="{{author}} posted <discussion>{{title}}</discussion>"
          values={{ author: activityAuthorName(activity), title: discussionTitle(activity) }}
          components={{ discussion: link }}
        />
      );
    } else {
      const project = content(activity).project;
      return (
        <Trans
          i18nKey="{{author}} posted <discussion>{{title}}</discussion> on the <project>{{projectName}}</project> project"
          values={{
            author: activityAuthorName(activity),
            title: discussionTitle(activity),
            projectName: project?.name,
          }}
          components={{ discussion: link, project: project ? projectLink(paths, project) : <React.Fragment /> }}
        />
      );
    }
  },

  feedItemAlignment(_activity: Activity): "items-start" | "items-center" {
    return "items-start";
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
    return content(activity).project.name;
  },
};

function content(activity: Activity): ActivityContentProjectDiscussionSubmitted {
  return activity.content as ActivityContentProjectDiscussionSubmitted;
}

function discussionTitle(activity: Activity): string {
  const { discussion, title } = content(activity);
  return discussion?.title ?? title ?? i18n.t("a discussion");
}

export default ProjectDiscussionSubmitted;
