import React from "react";
import { useTranslation } from "react-i18next";
import { Spinner } from "../Button/Spinner";
import { UnstyledButton } from "../Button/UnstalyedButton";
import { DateDisplay } from "../DateField";
import { isOverdue, parseDate } from "../utils/time";
import FormattedTime, { type FormattedTimePreferences } from "../FormattedTime";
import { IconChevronDown, IconChevronRight, IconChevronUp, IconGoal, IconProject } from "../icons";
import { BlackLink, DimmedLink } from "../Link";
import { ProgressBar } from "../ProgressBar";
import { StatusBadge } from "../StatusBadge";
import { formatNumber } from "../utils/formatting";
import type { WorkMapColumn, WorkMapSort } from "../ApiTypes";
import type { VisibleRow, WorkMapViewState, WorkMapV2Item } from "./filterWorkMap";
import { DueDateEditor, MapPerson, PersonEditor, type ItemEditing } from "./ItemFields";
import type { tableLayout } from "./tableLayout";

type TableSorting = Pick<WorkMapViewState, "sort" | "reverseSort"> & { onSort: (sort: WorkMapSort) => void };

export function columnLabels(t: (key: string) => string, showCompletionDate: boolean) {
  return {
    name: t("Name"),
    status: t("Status"),
    progress: t("Progress"),
    due_date: showCompletionDate ? t("Completed on") : t("Due date"),
    space: t("Space"),
    champion: t("Champion"),
    reviewer: t("Reviewer"),
    next_step: t("Next step"),
    last_check_in_date: t("Last check-in date"),
  };
}

export function Table({
  rows,
  layout,
  showCompletionDate = false,
  onToggle,
  formattedTimePreferences,
  itemEditing,
  quickAdd,
  organize,
  sorting,
}: {
  quickAdd?: (item: WorkMapV2Item) => React.ReactNode;
  itemEditing?: ItemEditing;
  organize?: {
    controls: (row: VisibleRow) => React.ReactNode;
    rowProps: (row: VisibleRow) => React.HTMLAttributes<HTMLTableRowElement>;
  };
  rows: VisibleRow[];
  layout: ReturnType<typeof tableLayout>;
  sorting?: TableSorting;
  showCompletionDate?: boolean;
  onToggle: (id: string) => void;
  formattedTimePreferences: FormattedTimePreferences;
}) {
  const { t } = useTranslation();
  const labels = columnLabels(t, showCompletionDate);
  const { phone, visibleColumns, widths } = layout;
  return (
    <div>
      <table className="w-full table-fixed border-collapse text-left text-sm">
        <colgroup>
          {visibleColumns.map((c) => (
            <col key={c} style={{ width: widths[c] }} />
          ))}
        </colgroup>
        <thead className="sticky top-0 z-10 h-9 border-b border-surface-outline bg-surface-dimmed text-xs text-content-dimmed dark:bg-[#282b32]">
          <tr>
            {visibleColumns.map((column) => (
              <ColumnHeader
                key={column}
                column={column}
                label={labels[column]}
                showCompletionDate={showCompletionDate}
                sorting={sorting}
              />
            ))}
          </tr>
        </thead>
        <tbody>
          {rows.map((row) => {
            const interactive = !row.contextOnly && !row.item.isPending;
            const showDetails = !row.contextOnly || (!row.outsideSpace && row.item.state === "closed");
            return (
              <tr
                key={row.item.id}
                aria-busy={row.item.isPending || undefined}
                {...organize?.rowProps(row)}
                className={`group/row ${row.item.isPending ? "opacity-60" : ""} h-[46px] border-b border-surface-outline/70 dark:border-[#303138] ${row.item.type === "goal" ? "bg-surface-dimmed dark:bg-[#272931]" : ""}`}
              >
                <th
                  scope="row"
                  colSpan={showDetails ? 1 : visibleColumns.length}
                  className="px-1 py-1 pl-2 text-left font-normal sm:pr-3 md:pl-4"
                >
                  <div className="relative flex items-center gap-1">
                    {organize?.controls(row)}
                    <RowName row={row} onToggle={onToggle} compact={phone} />
                    {interactive && quickAdd?.(row.item)}
                  </div>
                </th>
                {showDetails &&
                  visibleColumns
                    .filter((c) => c !== "name")
                    .map((column) => (
                      <Detail
                        key={column}
                        column={column}
                        item={row.item}
                        preferences={formattedTimePreferences}
                        phone={phone}
                        showCompletionDate={showCompletionDate}
                        editing={interactive ? itemEditing : undefined}
                      />
                    ))}
              </tr>
            );
          })}
        </tbody>
      </table>
    </div>
  );
}

function ColumnHeader({
  column,
  label,
  showCompletionDate,
  sorting,
}: {
  column: WorkMapColumn;
  label: string;
  showCompletionDate: boolean;
  sorting?: TableSorting;
}) {
  const sort = headerSort(column, showCompletionDate);
  const active = sort !== undefined && sort === sorting?.sort;
  const descending = (sort === "progress") !== (active && Boolean(sorting?.reverseSort));
  const Chevron = descending ? IconChevronDown : IconChevronUp;

  return (
    <th
      scope="col"
      aria-sort={active ? (descending ? "descending" : "ascending") : undefined}
      className="px-1 font-medium first:pl-2 sm:px-3 md:first:pl-4"
    >
      {sorting && sort ? (
        <UnstyledButton
          className="group/sort flex min-h-8 items-center gap-1 rounded text-left focus-visible:outline-2 focus-visible:outline-brand-1"
          onClick={() => sorting.onSort(sort)}
        >
          {label}
          <Chevron
            size={12}
            aria-hidden
            className={
              active ? "shrink-0" : "invisible shrink-0 group-hover/sort:visible group-focus-visible/sort:visible"
            }
          />
        </UnstyledButton>
      ) : (
        label
      )}
    </th>
  );
}

function headerSort(column: WorkMapColumn, showCompletionDate: boolean): WorkMapSort | undefined {
  switch (column) {
    case "name":
    case "status":
    case "progress":
      return column;
    case "due_date":
      return showCompletionDate ? undefined : column;
    default:
      return undefined;
  }
}

export function RowName({
  row,
  onToggle,
  compact = false,
}: {
  row: VisibleRow;
  onToggle: (id: string) => void;
  compact?: boolean;
}) {
  const { t } = useTranslation();
  const { item, children, expanded, depth } = row;
  const indentation = depth * (compact ? 14 : 24);
  const ItemIcon = item.type === "goal" ? IconGoal : IconProject;

  const Chevron = expanded ? IconChevronDown : IconChevronRight;
  const nameClass = `${compact ? "min-w-0 text-[13px] [overflow-wrap:anywhere]" : "truncate"} ${item.type === "goal" ? "font-semibold" : ""}`;

  return (
    <div
      className={`flex min-w-0 items-center ${row.outsideSpace ? "w-full" : ""} ${compact ? "gap-1" : "gap-2"}`}
      style={{ paddingInlineStart: compact ? `min(${indentation}px, 25%)` : indentation }}
    >
      {children.length ? (
        <UnstyledButton
          className="flex h-7 w-4 shrink-0 items-center justify-center rounded"
          aria-expanded={expanded}
          ariaLabel={expanded ? t("Collapse {{name}}", { name: item.name }) : t("Expand {{name}}", { name: item.name })}
          onClick={() => onToggle(item.id)}
        >
          <Chevron size={14} />
        </UnstyledButton>
      ) : (
        <span className="hidden w-4 shrink-0 sm:block" />
      )}
      <ItemIcon size={compact ? 18 : 23} className="shrink-0" />
      {item.isPending ? (
        <>
          <span className={nameClass} title={item.name}>
            {item.name}
          </span>
          <PendingSpinner />
        </>
      ) : (
        <BlackLink to={item.itemPath} underline="hover" title={item.name} className={nameClass}>
          {item.name}
        </BlackLink>
      )}
      {row.outsideSpace && item.space && (
        <span className="shrink-0 max-w-[50%] truncate text-xs text-content-dimmed" title={item.space.name}>
          {t("Parent goal · {{space}}", { space: item.space.name })}
        </span>
      )}
    </div>
  );
}

function PendingSpinner() {
  const [visible, setVisible] = React.useState(false);
  React.useEffect(() => {
    const timer = setTimeout(() => setVisible(true), 500);
    return () => clearTimeout(timer);
  }, []);
  if (!visible) return null;

  return (
    <div className="relative size-4 shrink-0" aria-hidden>
      <Spinner loading size="xxs" color="currentColor" />
    </div>
  );
}

function Detail({
  column,
  item,
  preferences,
  phone,
  showCompletionDate,
  editing,
}: {
  column: WorkMapColumn;
  item: WorkMapV2Item;
  preferences: FormattedTimePreferences;
  phone: boolean;
  showCompletionDate: boolean;
  editing?: ItemEditing;
}) {
  const { t } = useTranslation();
  const closed = item.state === "closed";
  switch (column) {
    case "status": {
      const status = closed ? closedStatus(item) : item.status;
      return (
        <td data-test-id="work-map-status" className={phone ? "px-1" : "px-3"}>
          <StatusBadge
            status={status}
            customLabel={status === "pending" ? t("Check-in pending") : status === "closed" ? t("Closed") : undefined}
            className="max-w-full !whitespace-normal"
          />
        </td>
      );
    }
    case "progress":
      if (closed) return <td />;
      return (
        <td className={phone ? "px-1" : "px-3"}>
          {item.progress === null ? (
            "—"
          ) : (
            <div className="w-[70px]">
              <ProgressBar
                size="compact"
                progress={item.progress}
                status={item.status === "outdated" ? undefined : item.status}
              />
              <span className="sr-only">
                {formatNumber(item.progress / 100, preferences.locale, { style: "percent" })}
              </span>
            </div>
          )}
        </td>
      );
    case "due_date": {
      if (showCompletionDate) {
        return <TimestampDateCell timestamp={item.completedOn} preferences={preferences} />;
      }
      const dueDate = item.timeframe?.contextualEndDate;
      const calendarDate = parseDate(dueDate?.date);
      const date = dueDate && calendarDate ? { ...dueDate, date: calendarDate } : null;
      const overdue = item.state === "active" && date && isOverdue(date.date, preferences.timezone);
      const value = (
        <span
          className={overdue ? "font-medium text-content-error dark:text-[#ff9694]" : undefined}
          title={overdue ? t("Overdue") : undefined}
        >
          {overdue && <span className="sr-only">{t("Overdue")} </span>}
          <DateDisplay date={date} locale={preferences.locale} placeholder="—" />
        </span>
      );
      const canEdit = editing?.canEditDueDate(item.id) && !(closed && item.type === "goal");
      return (
        <td className={`px-3 text-[13px] text-content-dimmed ${closed && calendarDate ? "line-through" : ""}`}>
          {editing && canEdit ? (
            <DueDateEditor item={item} date={date} editing={editing}>
              {value}
            </DueDateEditor>
          ) : (
            value
          )}
        </td>
      );
    }
    case "space": {
      const SpaceLink = closed ? DimmedLink : BlackLink;
      return (
        <td className="truncate px-3 text-[13px] text-content-dimmed">
          {item.space && item.spacePath && !item.isPending ? (
            <SpaceLink to={item.spacePath} underline="hover">
              {item.space.name}
            </SpaceLink>
          ) : (
            (item.space?.name ?? "—")
          )}
        </td>
      );
    }
    case "reviewer":
    case "champion": {
      const person = column === "reviewer" ? item.reviewer : item.owner;
      const path = column === "reviewer" ? item.reviewerPath : item.ownerPath;
      return (
        <td className="px-3">
          {editing?.canEditPeople(item.id) ? (
            <PersonEditor item={item} role={column} editing={editing} />
          ) : person ? (
            <MapPerson person={person} link={path ?? undefined} closed={closed} />
          ) : (
            "—"
          )}
        </td>
      );
    }
    case "next_step":
      if (closed) return <td />;
      return (
        <td className="truncate px-3 text-[13px] text-content-dimmed" title={item.nextStep}>
          {item.nextStep || "—"}
        </td>
      );
    case "last_check_in_date":
      return <TimestampDateCell timestamp={item.lastCheckInAt} preferences={preferences} />;
    default:
      return null;
  }
}

function TimestampDateCell({
  timestamp,
  preferences,
}: {
  timestamp?: string | null;
  preferences: FormattedTimePreferences;
}) {
  return (
    <td className="px-3 text-[13px]">
      {timestamp ? (
        <time dateTime={timestamp}>
          <FormattedTime {...preferences} time={new Date(timestamp)} format="short-date" />
        </time>
      ) : (
        "—"
      )}
    </td>
  );
}

function closedStatus(item: WorkMapV2Item) {
  if (item.status === "achieved") return item.type === "project" ? "completed" : "achieved";
  if (item.status === "missed") return "missed";
  return "closed";
}
