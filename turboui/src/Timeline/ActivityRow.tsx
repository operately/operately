import { shortName } from "../Avatar/AvatarWithName";
import { BlackLink } from "../Link";
import type { Person } from "../CommentSection/types";
import type { TestableElement } from "../TestableElement";
import React from "react";
import { FormattedTime, type FormattedTimePreferences } from "../FormattedTime";

interface ActivityRowProps extends TestableElement {
  icon: React.ReactNode;
  children: React.ReactNode;
  insertedAt: string;
  formattedTimePreferences: FormattedTimePreferences;
}

export function ActivityRow({
  icon,
  children,
  insertedAt,
  formattedTimePreferences,
  testId = "timeline-activity",
}: ActivityRowProps) {
  return (
    <div
      className="flex items-start gap-2 px-4 py-1.5 last:pb-0 text-[13px] leading-5 text-content-dimmed"
      data-test-id={testId}
    >
      <div className="flex h-5 w-4 shrink-0 items-center justify-center" aria-hidden="true">
        {icon}
      </div>
      <div className="min-w-0 flex-1 tracking-[-0.01em] text-pretty [overflow-wrap:anywhere]">{children}</div>
      <span className="shrink-0 text-xs leading-5">
        <FormattedTime {...formattedTimePreferences} time={insertedAt} format="relative-compact" />
      </span>
    </div>
  );
}

export function ActivityAuthor({ person }: { person: Person }) {
  const name = shortName(person.fullName);
  return person.profileLink ? (
    <BlackLink
      to={person.profileLink}
      underline="hover"
      className="font-medium text-content-dimmed hover:text-content-accent"
    >
      {name}
    </BlackLink>
  ) : (
    <span className="font-medium">{name}</span>
  );
}
