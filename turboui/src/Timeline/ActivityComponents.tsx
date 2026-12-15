import React from "react";
import { Trans } from "../Translate";
import { ActivityAuthor, ActivityRow } from "./ActivityRow";
import { IconSquareCheckFilled, IconSquareChevronsLeftFilled, IconFlag, IconFileText } from "../icons";
import type { ActivityProps } from "./types";

export function MilestoneCompletedActivity({ activity, formattedTimePreferences }: ActivityProps) {
  return (
    <ActivityRow
      icon={<IconSquareCheckFilled size={16} className="text-accent-1" />}
      insertedAt={activity.insertedAt}
      formattedTimePreferences={formattedTimePreferences}
    >
      <Trans
        i18nKey="<author/> completed the milestone"
        components={{ author: <ActivityAuthor person={activity.author} /> }}
      />
    </ActivityRow>
  );
}

export function MilestoneReopenedActivity({ activity, formattedTimePreferences }: ActivityProps) {
  return (
    <ActivityRow
      icon={<IconSquareChevronsLeftFilled size={16} className="text-yellow-500" />}
      insertedAt={activity.insertedAt}
      formattedTimePreferences={formattedTimePreferences}
    >
      <Trans
        i18nKey="<author/> re-opened the milestone"
        components={{ author: <ActivityAuthor person={activity.author} /> }}
      />
    </ActivityRow>
  );
}

export function MilestoneActivityItem({ activity, formattedTimePreferences }: ActivityProps) {
  const author = <ActivityAuthor person={activity.author} />;
  const components = { author, text: <span /> };
  const icon =
    activity.type === "milestone_description_updating" ? (
      <IconFileText size={14} />
    ) : (
      <IconFlag size={14} className={activity.type === "project_milestone_creation" ? "text-blue-500" : undefined} />
    );

  return (
    <ActivityRow icon={icon} insertedAt={activity.insertedAt} formattedTimePreferences={formattedTimePreferences}>
      {activity.content ? (
        <>
          {author} {activity.content}
        </>
      ) : activity.type === "project_milestone_creation" ? (
        <Trans i18nKey="<author/> <text>created the milestone</text>" components={components} />
      ) : activity.type === "milestone_description_updating" ? (
        <Trans i18nKey="<author/> <text>added a description</text>" components={components} />
      ) : (
        <Trans i18nKey="<author/> <text>updated the milestone</text>" components={components} />
      )}
    </ActivityRow>
  );
}
