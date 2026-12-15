import React from "react";
import { FormattedTime, type FormattedTimePreferences } from "../FormattedTime";

// Align the divider with the text after the 32px avatar and 12px gap.
// An activity or an earlier-replies control breaks the run of comments.
export const commentRowClass =
  "relative flex items-start gap-3 py-3 first:pt-2 last:pb-0 before:absolute before:start-11 before:end-0 before:top-0 before:border-stroke-base [[data-comment-row]+&]:before:border-t";

interface CommentBylineProps {
  children: React.ReactNode;
  timestamp: string;
  formattedTimePreferences: FormattedTimePreferences;
}

export function CommentByline({ children, timestamp, formattedTimePreferences }: CommentBylineProps) {
  return (
    <span className="flex min-h-7 min-w-0 flex-wrap items-center gap-x-2">
      {children && <span className="font-semibold text-content-accent [overflow-wrap:anywhere]">{children}</span>}
      <span className="inline-flex items-center gap-2 text-[13px] leading-5 text-content-dimmed">
        {children && <span aria-hidden>·</span>}
        <time dateTime={timestamp}>
          <FormattedTime {...formattedTimePreferences} time={timestamp} format="relative-compact" />
        </time>
      </span>
    </span>
  );
}
