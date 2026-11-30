import React from "react";
import type { Comment, Discussion, Project } from "@/api";
import type { FeedItemProps } from "../interfaces";
import { Link } from "turboui";
import i18n from "@/i18n";
import { Trans } from "../i18n";
import { activityAuthorName, commentPath, projectLink } from "../feedItemLinks";

type Props = FeedItemProps & {
  discussion?: Discussion | null;
  comment?: Comment | null;
  title?: string | null;
  project: Project;
};

export function ProjectDiscussionReplyTitle({ activity, page, paths, discussion, comment, title, project }: Props) {
  const author = activityAuthorName(activity);
  const path = discussion ? paths.projectDiscussionPath(discussion.id) : null;
  const discussionTitle = discussion?.title ?? title ?? i18n.t("a discussion");
  const components = {
    action:
      path && comment?.id ? <Link to={commentPath(path, comment)}>{i18n.t("commented")}</Link> : <React.Fragment />,
    discussion: path ? <Link to={path}>{discussionTitle}</Link> : <React.Fragment />,
    project: projectLink(paths, project),
  };
  const values = { author, title: discussionTitle, projectName: project.name };

  if (page === "project") {
    return (
      <Trans
        i18nKey="{{author}} <action>commented</action> on <discussion>{{title}}</discussion>"
        values={values}
        components={components}
      />
    );
  }

  return (
    <Trans
      i18nKey="{{author}} <action>commented</action> on <discussion>{{title}}</discussion> in the <project>{{projectName}}</project> project"
      values={values}
      components={components}
    />
  );
}
