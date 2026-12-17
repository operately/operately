import React from "react";
import { useTranslation } from "react-i18next";
import { AvatarList } from "../Avatar";
import { IconCircleDashed } from "../icons";
import { StatusSelector } from "../StatusSelector";
import type { Task } from "../TaskBoard/types";
import classNames from "../utils/classnames";
import { isOverdue } from "../utils/time";

const colors = {
  gray: "border-content-subtle bg-surface-dimmed text-content-dimmed",
  blue: "border-callout-info-content bg-callout-info-bg text-callout-info-content",
  green: "border-callout-success-content bg-callout-success-bg text-callout-success-content",
  red: "border-callout-error-content bg-callout-error-bg text-callout-error-content",
  orange: "border-orange-500 bg-orange-50 text-orange-800 dark:bg-orange-950/40 dark:text-orange-300",
  yellow: "border-yellow-500 bg-yellow-50 text-yellow-800 dark:bg-yellow-950/40 dark:text-yellow-300",
  purple: "border-purple-500 bg-purple-50 text-purple-800 dark:bg-purple-950/40 dark:text-purple-300",
  pink: "border-pink-500 bg-pink-50 text-pink-800 dark:bg-pink-950/40 dark:text-pink-300",
  teal: "border-teal-500 bg-teal-50 text-teal-800 dark:bg-teal-950/40 dark:text-teal-300",
};

export function TaskCard({ task, expanded, timezone }: { task: Task; expanded?: boolean; timezone: string }) {
  const { t } = useTranslation();
  const people = task.assignees ?? [];
  const status = task.status;
  const Icon = status ? StatusSelector.STATUS_ICON_COMPONENTS[status.icon] : IconCircleDashed;
  const label = status?.label ?? t("No status");
  const names = people.map((person) => person.fullName).join(", ");
  const overdue = Boolean(task.dueDate && !status?.closed && isOverdue(task.dueDate.date, timezone));
  const overdueLabel = overdue ? t("Overdue") : null;

  return (
    <div
      data-task-status={status?.value}
      data-test-id={`calendar-task-${task.id}`}
      title={[task.title, label, overdueLabel, names].filter(Boolean).join(" · ")}
      className={classNames(
        "w-full min-w-0 rounded border-l-2 px-1.5 text-left",
        expanded ? "py-2" : "py-1",
        colors[StatusSelector.displayColor(status)],
      )}
    >
      <div
        className={classNames(
          "font-semibold text-content-accent",
          expanded ? "whitespace-normal text-sm" : "truncate text-xs",
        )}
        style={expanded ? { overflowWrap: "anywhere" } : undefined}
      >
        {task.title}
      </div>
      <div className="mt-0.5 flex min-w-0 items-center gap-1">
        <span className="flex min-w-0 flex-1 items-center gap-1 text-[11px] font-medium">
          <Icon size={12} className="shrink-0" />
          <span data-test-id="calendar-task-status-label" className="truncate">
            {label}
          </span>
        </span>
        {people.length > 0 && (
          <span className="shrink-0" role="img" aria-label={names}>
            <AvatarList people={people} size={16} maxElements={2} stacked stackSpacing="-space-x-1.5" wrap={false} />
          </span>
        )}
      </div>
      {overdueLabel && (
        <div data-test-id="calendar-task-overdue" className="text-[11px] font-semibold text-content-error">
          {overdueLabel}
        </div>
      )}
    </div>
  );
}
