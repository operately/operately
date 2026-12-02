import React from "react";
import { useTranslation } from "react-i18next";

import { Avatar, AvatarPerson } from "../Avatar";
import { MentionedPersonLookupFn } from "../RichEditor";
import classNames from "../utils/classnames";
import { DivLink } from "../Link";
import { Summary } from "../RichContent";
import FormattedTime, { type FormattedTimePreferences } from "../FormattedTime";
import { CommentCountIndicator } from "../CommentCountIndicator";
import { StatusBadge } from "../StatusBadge";
import { ScheduledPostDate, ScheduledPostLabel } from "../SchedulePosting";

namespace DiscussionCard {
  interface Discussion {
    id: string;
    title: string;
    author: AvatarPerson | null;
    date: Date | null;
    link: string;
    content: string;
    commentCount: number;
    state?: "draft" | "scheduled" | "published" | null;
    scheduledAt?: string | null;
  }

  export interface Props {
    discussion: Discussion;
    mentionedPersonLookup: MentionedPersonLookupFn;
    formattedTimePreferences: FormattedTimePreferences;
  }
}

export function DiscussionCard({ discussion, mentionedPersonLookup, formattedTimePreferences }: DiscussionCard.Props) {
  const { t } = useTranslation();
  const scheduledAt = discussion.state === "scheduled" ? discussion.scheduledAt : null;
  const className = classNames(
    "flex gap-4 items-center",
    "py-3 px-3",
    "last:border-b border-t border-stroke-base",
    "cursor-pointer hover:bg-surface-highlight",
  );

  return (
    <DivLink to={discussion.link} className={className}>
      <div className="flex gap-4 flex-1" data-discussion-state={discussion.state}>
        {discussion.author && (
          <div className="shrink-0">
            <Avatar person={discussion.author} size="large" />
          </div>
        )}

        <div className="flex-1 h-full">
          <div className="flex items-center gap-2 mb-1">
            <div className="font-semibold leading-none">{discussion.title}</div>
            {discussion.state === "draft" && (
              <StatusBadge
                status="pending"
                customLabel={t("Draft")}
                hideIcon
                className="scale-95 inline-block shrink-0"
              />
            )}
            {discussion.state === "scheduled" && <ScheduledPostLabel />}
          </div>
          <div className="break-words">
            <Summary content={discussion.content} characterCount={130} mentionedPersonLookup={mentionedPersonLookup} />
          </div>

          <div className="flex gap-1 mt-1 text-xs">
            {discussion.author && (
              <div className="text-sm text-content-dimmed">{discussion.author.fullName}</div>
            )}
            {discussion.author && (scheduledAt || discussion.date) && (
              <div className="text-sm text-content-dimmed">·</div>
            )}
            {scheduledAt && (
              <ScheduledPostDate scheduledAt={scheduledAt} formattedTimePreferences={formattedTimePreferences} />
            )}
            {!scheduledAt && discussion.date && (
              <div className="text-sm text-content-dimmed">
                <FormattedTime {...formattedTimePreferences} time={discussion.date} format="relative-weekday-or-date" />
              </div>
            )}
          </div>
        </div>
      </div>

      <CommentCountIndicator count={discussion.commentCount} size={28} />
    </DivLink>
  );
}
