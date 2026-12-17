import React from "react";
import { useTranslation } from "react-i18next";
import type { TFunction } from "i18next";
import {
  addDays,
  addMonths,
  addQuarters,
  addWeeks,
  differenceInCalendarDays,
  differenceInCalendarMonths,
  differenceInCalendarQuarters,
  differenceInCalendarWeeks,
  startOfMonth,
  startOfQuarter,
  startOfWeek,
} from "date-fns";
import type { WorkMapTimelineScale } from "../ApiTypes";
import { SecondaryButton } from "../Button";
import type { FormattedTimePreferences } from "../FormattedTime";
import { IconArrowLeft, IconArrowRight, IconChevronLeft, IconChevronRight } from "../icons";
import { Menu, MenuActionItem } from "../Menu";
import { formatDate } from "../utils/formatting";
import { parseDate } from "../utils/time";
import { dateInTimezone } from "../utils/timezone";
import type { VisibleRow, WorkMapV2Item } from "./filterWorkMap";
import { Tooltip } from "../Tooltip";
import { RowName } from "./Table";
import { useElementWidth } from "./useElementWidth";

const MIN_PERIOD_WIDTH = 112;
const FALLBACK_PANE_WIDTH = 900;

/**
 * `periodsPerPage` is how many periods fit on a wide screen.
 * `pageStart` aligns a full page to a natural boundary (e.g. months start at the quarter).
 */
const calendars = {
  weeks: {
    periodStart: startOfWeek,
    pageStart: startOfWeek,
    add: addWeeks,
    difference: differenceInCalendarWeeks,
    periodsPerPage: 6,
  },
  months: {
    periodStart: startOfMonth,
    pageStart: startOfQuarter,
    add: addMonths,
    difference: differenceInCalendarMonths,
    periodsPerPage: 3,
  },
  quarters: {
    periodStart: startOfQuarter,
    pageStart: (date: Date) => addQuarters(startOfQuarter(date), -1),
    add: addQuarters,
    difference: differenceInCalendarQuarters,
    periodsPerPage: 4,
  },
};

type Calendar = (typeof calendars)[WorkMapTimelineScale];

interface Viewport {
  left: number;
  right: number;
}

export function Timeline({
  rows,
  onToggle,
  scale,
  onScale,
  preferences,
}: {
  rows: VisibleRow[];
  onToggle: (id: string) => void;
  scale: WorkMapTimelineScale;
  onScale: (value: WorkMapTimelineScale) => void;
  preferences: FormattedTimePreferences;
}) {
  const { t } = useTranslation();
  const { locale, timezone } = preferences;
  const today = dateInTimezone(new Date(), timezone);
  const calendar = calendars[scale];

  const pane = React.useRef<HTMLDivElement>(null);
  const paneWidth = useElementWidth(pane, FALLBACK_PANE_WIDTH);
  const [anchor, setAnchor] = React.useState<Date | null>(null);
  const [scrollLeft, setScrollLeft] = React.useState(0);

  const visiblePeriods = Math.max(1, Math.min(calendar.periodsPerPage, Math.floor(paneWidth / MIN_PERIOD_WIDTH)));
  const periodWidth = paneWidth / visiblePeriods;
  const showsFullPage = visiblePeriods === calendar.periodsPerPage;
  const defaultAnchor = showsFullPage ? calendar.pageStart(today) : calendar.periodStart(today);

  // Render one page of periods before and after the anchor so native horizontal scrolling has room.
  // The arrow buttons re-anchor, so they can move beyond this window.
  const timelineStart = calendar.add(calendar.periodStart(anchor ?? defaultAnchor), -calendar.periodsPerPage);
  const periodCount = calendar.periodsPerPage * 3;
  const positionOf = (date: Date) => datePosition(date, timelineStart, calendar, periodWidth);

  React.useLayoutEffect(() => {
    if (!pane.current) return;
    pane.current.scrollLeft = calendar.periodsPerPage * periodWidth;
    setScrollLeft(pane.current.scrollLeft);
  }, [anchor, periodWidth, calendar]);

  const viewport: Viewport = { left: scrollLeft, right: scrollLeft + paneWidth };
  const firstVisible = calendar.add(timelineStart, Math.floor((viewport.left + 0.5) / periodWidth));
  const lastVisible = addDays(calendar.add(timelineStart, Math.ceil((viewport.right - 0.5) / periodWidth)), -1);
  const todayIsVisible = firstVisible <= today && today <= lastVisible;

  const changeScale = (next: WorkMapTimelineScale) => {
    if (next === scale) return;
    setAnchor(todayIsVisible ? null : firstVisible);
    onScale(next);
  };

  return (
    <section aria-label={t("Timeline")}>
      <TimelineToolbar
        range={formatVisibleRange(firstVisible, lastVisible, scale, locale)}
        scale={scale}
        onPrevious={() => setAnchor(calendar.add(firstVisible, -visiblePeriods))}
        onNext={() => setAnchor(calendar.add(firstVisible, visiblePeriods))}
        onToday={() => setAnchor(defaultAnchor)}
        onScale={changeScale}
      />

      <div className="flex border-t border-surface-outline text-sm">
        <NameColumn rows={rows} onToggle={onToggle} />

        <div
          ref={pane}
          className="min-w-0 flex-1 overflow-x-auto"
          onScroll={(e) => setScrollLeft(e.currentTarget.scrollLeft)}
        >
          <div className="relative" style={{ width: periodWidth * periodCount }}>
            <PeriodHeaders
              timelineStart={timelineStart}
              periodCount={periodCount}
              periodWidth={periodWidth}
              calendar={calendar}
              scale={scale}
              locale={locale}
            />
            <PeriodGridLines periodCount={periodCount} periodWidth={periodWidth} />
            <TodayMarker
              today={today}
              x={positionOf(today)}
              timelineWidth={periodWidth * periodCount}
              locale={locale}
            />

            {rows.map(({ item }) => (
              <div
                key={item.id}
                className={`relative h-[42px] overflow-hidden border-b border-surface-outline/70 dark:border-[#303138] ${item.type === "goal" ? "bg-surface-dimmed dark:bg-[#272931]" : ""}`}
              >
                <TimelineMark item={item} positionOf={positionOf} viewport={viewport} locale={locale} />
              </div>
            ))}
          </div>
        </div>
      </div>
    </section>
  );
}

/** Horizontal pixel offset of `date`, interpolating by day inside its period. */
function datePosition(date: Date, timelineStart: Date, calendar: Calendar, periodWidth: number) {
  const periodIndex = calendar.difference(date, timelineStart);
  const periodStart = calendar.add(timelineStart, periodIndex);
  const periodDays = differenceInCalendarDays(calendar.add(periodStart, 1), periodStart);
  const daysIntoPeriod = differenceInCalendarDays(date, periodStart);

  return periodWidth * (periodIndex + daysIntoPeriod / periodDays);
}

function formatVisibleRange(first: Date, last: Date, scale: WorkMapTimelineScale, locale: string) {
  return new Intl.DateTimeFormat(locale, {
    month: "short",
    ...(scale === "weeks" ? { day: "numeric" as const } : {}),
    year: "numeric",
  }).formatRange(first, last);
}

function formatPeriodLabel(date: Date, scale: WorkMapTimelineScale, locale: string, t: TFunction) {
  switch (scale) {
    case "quarters":
      return t("Q{{quarter}} {{year}}", {
        quarter: Math.floor(date.getMonth() / 3) + 1,
        year: date.getFullYear().toString(),
      });
    case "months":
      return formatDate(date, locale, { month: "long" });
    case "weeks":
      return formatDate(date, locale, { month: "short", day: "numeric" });
  }
}

function TimelineToolbar({
  range,
  scale,
  onPrevious,
  onNext,
  onToday,
  onScale,
}: {
  range: string;
  scale: WorkMapTimelineScale;
  onPrevious: () => void;
  onNext: () => void;
  onToday: () => void;
  onScale: (value: WorkMapTimelineScale) => void;
}) {
  const { t } = useTranslation();
  const scaleLabels: Record<WorkMapTimelineScale, string> = {
    weeks: t("Weeks"),
    months: t("Months"),
    quarters: t("Quarters"),
  };

  return (
    <div className="flex min-h-12 flex-wrap items-center gap-1.5 px-4 py-1 sm:px-7">
      <strong className="mr-1.5 text-sm font-semibold sm:text-[15px]">{range}</strong>

      <SecondaryButton
        size="xs"
        className="!inline-flex h-7 w-[30px] items-center justify-center !p-0"
        ariaLabel={t("Previous")}
        icon={IconChevronLeft}
        onClick={onPrevious}
      >
        <span className="sr-only">{t("Previous")}</span>
      </SecondaryButton>
      <SecondaryButton
        size="xs"
        className="!inline-flex h-7 w-[30px] items-center justify-center !p-0"
        ariaLabel={t("Next")}
        icon={IconChevronRight}
        onClick={onNext}
      >
        <span className="sr-only">{t("Next")}</span>
      </SecondaryButton>
      <SecondaryButton size="xs" className="h-7 !text-[13px] !font-medium !leading-[18px]" onClick={onToday}>
        {t("Today")}
      </SecondaryButton>

      <div className="ml-auto">
        <Menu triggerLabel={scaleLabels[scale]} triggerClassName="!text-[13px]" align="end" size="tiny">
          {(Object.keys(calendars) as WorkMapTimelineScale[]).map((key) => (
            <MenuActionItem key={key} onClick={() => onScale(key)}>
              {scaleLabels[key]}
            </MenuActionItem>
          ))}
        </Menu>
      </div>
    </div>
  );
}

function NameColumn({ rows, onToggle }: { rows: VisibleRow[]; onToggle: (id: string) => void }) {
  const { t } = useTranslation();

  return (
    <div className="w-[45%] shrink-0 border-r border-surface-outline sm:w-[28%]">
      <div className="flex h-9 items-center border-b border-surface-outline bg-surface-dimmed px-4 text-xs font-medium text-content-dimmed dark:bg-[#282b32]">
        {t("Name")}
      </div>
      {rows.map((row) => (
        <div
          key={row.item.id}
          aria-busy={row.item.isPending || undefined}
          className={`flex ${row.item.isPending ? "opacity-60" : ""} h-[42px] items-center overflow-hidden border-b border-surface-outline/70 dark:border-[#303138] px-2 sm:px-4 ${row.item.type === "goal" ? "bg-surface-dimmed dark:bg-[#272931]" : ""}`}
        >
          <RowName row={row} onToggle={onToggle} />
        </div>
      ))}
    </div>
  );
}

function PeriodHeaders({
  timelineStart,
  periodCount,
  periodWidth,
  calendar,
  scale,
  locale,
}: {
  timelineStart: Date;
  periodCount: number;
  periodWidth: number;
  calendar: Calendar;
  scale: WorkMapTimelineScale;
  locale: string;
}) {
  const { t } = useTranslation();

  return (
    <div className="flex h-9 border-b border-surface-outline bg-surface-dimmed text-xs font-medium text-content-dimmed dark:bg-[#282b32]">
      {Array.from({ length: periodCount }, (_, i) => (
        <div key={i} style={{ width: periodWidth }} className="flex items-center px-2.5">
          {formatPeriodLabel(calendar.add(timelineStart, i), scale, locale, t)}
        </div>
      ))}
    </div>
  );
}

function PeriodGridLines({ periodCount, periodWidth }: { periodCount: number; periodWidth: number }) {
  return (
    <div aria-hidden className="pointer-events-none absolute inset-0 z-[1] flex">
      {Array.from({ length: periodCount }, (_, i) => (
        <span
          key={i}
          className="border-r border-surface-outline dark:border-[#454650]"
          style={{ width: periodWidth }}
        />
      ))}
    </div>
  );
}

function TodayMarker({
  today,
  x,
  timelineWidth,
  locale,
}: {
  today: Date;
  x: number;
  timelineWidth: number;
  locale: string;
}) {
  if (x < 0 || x >= timelineWidth) return null;

  return (
    <div className="pointer-events-none absolute inset-y-0 z-[1] border-l border-indigo-400" style={{ left: x }}>
      <span className="absolute top-1.5 -translate-x-1/2 z-[1] whitespace-nowrap rounded bg-indigo-600 px-2 py-[3px] text-xs font-medium text-white-1 dark:bg-[#506aaf]">
        {formatDate(today, locale, { month: "short", day: "numeric" })}
      </span>
    </div>
  );
}

function formatMarkDate(date: Date, locale: string, { includeYear = false } = {}) {
  return formatDate(
    date,
    locale,
    includeYear ? { month: "short", year: "numeric" } : { month: "short", day: "numeric" },
  );
}

interface BarLayout {
  bounds: { left: number; width: number };
  startsBeforeView: boolean;
  endsAfterView: boolean;
}

function TimelineMark({
  item,
  positionOf,
  viewport,
  locale,
}: {
  item: WorkMapV2Item;
  positionOf: (date: Date) => number;
  viewport: Viewport;
  locale: string;
}) {
  const { t } = useTranslation();
  const start = parseDate(item.timeframe?.contextualStartDate?.date);
  const end = parseDate(item.timeframe?.contextualEndDate?.date);

  if (!start && !end) {
    return (
      <span className="absolute top-3 text-xs text-content-dimmed" style={{ left: viewport.left + 10 }}>
        {t("No dates")}
      </span>
    );
  }

  if (!start && end) {
    const x = positionOf(end);
    if (x < viewport.left || x >= viewport.right) return null;
    const labelOnLeft = viewport.right - x < 96 && x - viewport.left > viewport.right - x;

    return (
      <Tooltip
        size="sm"
        content={`${item.name} · ${t("Due {{date}}", { date: formatDate(end, locale, { dateStyle: "medium" }) })}`}
      >
        <span tabIndex={0} className="absolute top-3 z-[1] text-xs" style={{ left: x }}>
          <span aria-hidden className="inline-block size-2 rotate-45 bg-indigo-600 dark:bg-indigo-300" />
          <span className={`absolute top-0 whitespace-nowrap ${labelOnLeft ? "right-full mr-1" : "left-full ml-1"}`}>
            {t("Due {{date}}", { date: formatMarkDate(end, locale) })}
          </span>
        </span>
      </Tooltip>
    );
  }

  if (!start) return null;

  const layout = barLayout(start, end, positionOf, viewport);
  if (!layout) return null;

  const dates = new Intl.DateTimeFormat(locale, { dateStyle: "medium" });
  const range = end && end >= start ? dates.formatRange(start, end) : dates.format(start);
  return (
    <Tooltip
      size="sm"
      content={
        <div>
          {item.name}
          <div className="text-content-dimmed">{range}</div>
        </div>
      }
    >
      <div
        tabIndex={0}
        aria-label={`${item.name} · ${range}`}
        className="absolute top-2 z-[1] h-6 rounded focus-visible:outline-2 focus-visible:outline-brand-1"
        style={layout.bounds}
      >
        {item.type === "goal" ? (
          <GoalBar start={start} end={end} layout={layout} locale={locale} />
        ) : (
          <ProjectBar item={item} layout={layout} positionOf={positionOf} locale={locale} />
        )}
      </div>
    </Tooltip>
  );
}

/** Clips the bar to the visible viewport. Returns null when the bar is entirely off-screen. */
function barLayout(
  start: Date,
  end: Date | null,
  positionOf: (date: Date) => number,
  viewport: Viewport,
): BarLayout | null {
  const barStart = positionOf(start);
  const barEnd = end ? positionOf(addDays(end, 1)) : viewport.right;
  const left = Math.max(viewport.left, barStart);
  const right = Math.min(viewport.right, barEnd);
  if (right <= left) return null;

  return {
    bounds: { left, width: right - left },
    startsBeforeView: barStart < viewport.left,
    endsAfterView: barEnd > viewport.right,
  };
}

function GoalBar({ start, end, layout, locale }: { start: Date; end: Date | null; layout: BarLayout; locale: string }) {
  const { startsBeforeView, endsAfterView } = layout;

  return (
    <div className="flex h-6 justify-between gap-2 overflow-hidden whitespace-nowrap border-b-2 border-[#cf8872] px-1 text-xs text-orange-800 dark:text-[#efae97]">
      <span className="flex items-center gap-1">
        {startsBeforeView && <IconArrowLeft size={13} />}
        {formatMarkDate(start, locale, { includeYear: startsBeforeView })}
      </span>
      <span className="flex items-center gap-1">
        {end && formatMarkDate(end, locale, { includeYear: endsAfterView })}
        {endsAfterView && <IconArrowRight size={13} />}
      </span>
    </div>
  );
}

// Measure the intrinsic text width independently of the clipped bar as the timeline scrolls.
function BarLabel({ text, available }: { text: string; available: number }) {
  const ref = React.useRef<HTMLSpanElement>(null);
  const width = useElementWidth(ref, Infinity);
  return (
    <span
      ref={ref}
      className="inline-block w-max whitespace-nowrap"
      style={{ visibility: width <= available ? "visible" : "hidden" }}
    >
      {text}
    </span>
  );
}

function ProjectBar({
  locale,
  item,
  layout,
  positionOf,
}: {
  locale: string;
  item: WorkMapV2Item;
  layout: BarLayout;
  positionOf: (date: Date) => number;
}) {
  const { bounds, startsBeforeView, endsAfterView } = layout;
  const milestones = visibleMilestones(item, bounds, positionOf);
  // Keep the milestone at its date when a continuation arrow would cover it.
  const leftSpace = milestones[0]?.x ?? bounds.width;
  const rightSpace = bounds.width - (milestones.at(-1)?.x ?? 0);
  const showLeft = startsBeforeView && leftSpace >= 24;
  const showRight = endsAfterView && rightSpace >= 24 && (!showLeft || bounds.width >= 40);
  const room = leftSpace - 16 - (showLeft ? 15 : 0) - (showRight && !milestones.length ? 15 : 0);
  return (
    <div
      className={`relative flex h-6 items-center overflow-hidden rounded text-xs ${projectStatusColors(item.status)} ${startsBeforeView ? "rounded-l-none" : "border-l-[3px]"}`}
    >
      {showLeft && <IconArrowLeft aria-hidden size={13} className="absolute left-1" />}
      <span className={showLeft ? "ml-5" : "ml-2"}>
        <BarLabel text={item.name} available={room} />
      </span>
      {showRight && <IconArrowRight aria-hidden size={13} className="absolute right-1" />}
      {milestones.map((milestone, i) => {
        const nextX = milestones[i + 1]?.x ?? bounds.width - (showRight ? 18 : 0);
        const date = formatDate(milestone.due, locale, { dateStyle: "medium" });
        return (
          <Tooltip key={milestone.id} size="sm" content={`${milestone.title} · ${date}`}>
            <span
              tabIndex={0}
              aria-label={`${milestone.title} · ${date}`}
              className="absolute top-1 flex h-4 items-center gap-1 whitespace-nowrap"
              style={{
                left: Math.max(1, Math.min(milestone.x - 3, bounds.width - 11)),
                maxWidth: Math.max(6, nextX - milestone.x),
              }}
            >
              <span aria-hidden className="size-1.5 shrink-0 rotate-45 bg-current" />
              <BarLabel text={milestone.title} available={nextX - milestone.x - 18} />
            </span>
          </Tooltip>
        );
      })}
    </div>
  );
}

/** Milestones inside the bar, with `x` relative to the bar's left edge, sorted left to right. */
function visibleMilestones(item: WorkMapV2Item, bounds: BarLayout["bounds"], positionOf: (date: Date) => number) {
  return (item.milestones ?? [])
    .flatMap((milestone) => {
      const due = parseDate(milestone.timeframe?.contextualEndDate?.date);
      if (!due) return [];

      const x = positionOf(due) - bounds.left;
      const insideBar = x >= 0 && x < bounds.width;
      return insideBar ? [{ id: milestone.id, title: milestone.title, due, x }] : [];
    })
    .sort((a, b) => a.x - b.x);
}

function projectStatusColors(status: WorkMapV2Item["status"]) {
  switch (status) {
    case "caution":
      return "border-amber-400 bg-amber-100 text-amber-900 dark:bg-[#493c29] dark:text-[#f7c975]";
    case "off_track":
      return "border-red-400 bg-red-100 text-red-900 dark:bg-red-950 dark:text-red-200";
    default:
      return "border-blue-400 bg-blue-100 text-blue-900 dark:bg-[#303d59] dark:text-[#b4c7ff]";
  }
}
