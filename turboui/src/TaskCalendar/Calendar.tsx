import React from "react";
import FullCalendar, { type CalendarOptions, type CalendarRef } from "@fullcalendar/react";
import dayGrid from "@fullcalendar/react/daygrid";
import interaction, { Draggable } from "@fullcalendar/react/interaction";
import classic from "@fullcalendar/react/themes/classic";
import de from "@fullcalendar/react/locales/de";
import es from "@fullcalendar/react/locales/es";
import fr from "@fullcalendar/react/locales/fr";
import ptBr from "@fullcalendar/react/locales/pt-br";
import ru from "@fullcalendar/react/locales/ru";
import "@fullcalendar/react/skeleton.css";
import "@fullcalendar/react/themes/classic/theme.css";
import { useTranslation } from "react-i18next";

import { PrimaryButton, SecondaryButton } from "../Button";
import { UnstyledButton } from "../Button/UnstalyedButton";
import type { DateField } from "../DateField";
import { FormattedTime } from "../FormattedTime";
import { IconChevronLeft, IconChevronRight, IconCalendarMinus, IconPlus } from "../icons";
import { TaskSlideIn } from "../TaskBoard/KanbanView/TaskSlideIn";
import { useTaskCreateShortcut } from "../TaskBoard/hooks/useTaskCreateShortcut";
import { useBoardTaskSlideIn } from "../TaskBoard/hooks/useBoardTaskSlideIn";
import { TaskCreationModal } from "../TaskCreationModal";
import { ViewToggle } from "../ViewToggle";
import { formatDate } from "../utils/formatting";
import { toDateWithoutTime } from "../utils/time";
import { dateInTimezone, zonedDateTimeToDate } from "../utils/timezone";
import { useWindowSizeBreakpoints } from "../utils/useWindowSizeBreakpoint";
import { TaskCard } from "./TaskCard";
import { useGridPointerGuard } from "./useGridPointerGuard";
import { useOverflowPopoverPosition } from "./useOverflowPopoverPosition";
import type { TaskCalendarProps } from ".";

const plugins = [dayGrid, interaction, classic];
const views: CalendarOptions["views"] = {
  dayGridWeek: {
    dayMaxEvents: false,
    titleFormat: { year: "numeric", month: "short", day: "numeric" },
    dayHeaderFormat: { weekday: "short", month: "short", day: "numeric" },
  },
};
const locales = [de, es, fr, ptBr, ru];
// Keep the overflow trigger out of the interaction plugin’s drag-start handler.
const stopDragStart = (event: Event) => event.stopPropagation();

export function Calendar(props: TaskCalendarProps) {
  const { t, i18n } = useTranslation();
  const phone = useWindowSizeBreakpoints() === "xs";
  const { locale, timezone } = props.formattedTimePreferences;
  const language = i18n.resolvedLanguage?.toLowerCase();
  const calendarLocale = React.useMemo(
    () => ({
      ...locales.find((pack) => pack.code === language),
      code: locale,
    }),
    [language, locale],
  );
  const calendar = React.useRef<CalendarRef>(null);
  const grid = useGridPointerGuard();
  const tray = React.useRef<HTMLElement>(null);
  const [trayOpen, setTrayOpen] = React.useState(false);
  const [title, setTitle] = React.useState("");
  const [view, setView] = React.useState("dayGridMonth");
  const [range, setRange] = React.useState<{ start: Date; end: Date } | null>(null);
  const [draft, setDraft] = React.useState<{ dueDate: DateField.ContextualDate | null } | null>(null);
  const tasks = React.useMemo(
    () => props.tasks.filter((task) => !task.archivedAt && !task._isHelperTask),
    [props.tasks],
  );
  const datedTasks = React.useMemo(() => {
    const unfinished: typeof tasks = [];
    const completed: typeof tasks = [];
    for (const task of tasks) {
      if (!task.dueDate) continue;
      if (task.status?.closed) completed.push(task);
      else unfinished.push(task);
    }
    return [...unfinished, ...completed];
  }, [tasks]);
  const events = React.useMemo(
    () =>
      datedTasks.flatMap((task, calendarOrder) =>
        task.dueDate
          ? [
              {
                id: task.id,
                title: task.title,
                start: toDateWithoutTime(task.dueDate.date),
                allDay: true,
                extendedProps: { task, calendarOrder },
              },
            ]
          : [],
      ),
    [datedTasks],
  );
  const undated = tasks.filter((task) => !task.dueDate);
  const tasksByDate = React.useMemo(() => {
    const grouped = new Map<string, typeof tasks>();
    for (const task of datedTasks) {
      if (!task.dueDate) continue;
      const date = toDateWithoutTime(task.dueDate.date);
      const tasksForDate = grouped.get(date);
      if (tasksForDate) tasksForDate.push(task);
      else grouped.set(date, [task]);
    }
    return grouped;
  }, [datedTasks]);
  const agendaDates = React.useMemo(() => {
    if (!range) return [];
    const dates: Date[] = [];
    for (const date = new Date(range.start); date < range.end; date.setDate(date.getDate() + 1)) {
      dates.push(new Date(date));
    }
    return dates;
  }, [range]);
  const { selectedTaskId, setSelectedTaskId, taskPageProps } = useBoardTaskSlideIn(props, tasks);
  const editable = props.canEdit && Boolean(props.onTaskDueDateChange);
  const canCreate = props.canEdit && Boolean(props.onTaskCreate);
  const today = React.useCallback(() => toDateWithoutTime(dateInTimezone(new Date(), timezone)), [timezone]);
  const overflowPopover = useOverflowPopoverPosition();

  const openTaskCreator = () => setDraft({ dueDate: null });
  useTaskCreateShortcut({
    enabled: canCreate && !draft && !selectedTaskId,
    isActive: () =>
      !document.querySelector(
        '[aria-modal="true"], [role="menu"][data-state="open"], [role="listbox"][data-state="open"]',
      ),
    onOpen: openTaskCreator,
  });

  function dueDate(date: Date): DateField.ContextualDate {
    return {
      date,
      dateType: "day",
      value: formatDate(date, locale, { year: "numeric", month: "short", day: "numeric" }),
    };
  }

  React.useEffect(() => {
    if (!tray.current || !editable || !trayOpen) return;
    const draggable = new Draggable(tray.current, {
      itemSelector: "[data-undated-task]",
      eventData: (el) => ({ title: el.textContent ?? "", create: false }),
    });
    return () => draggable.destroy();
  }, [editable, trayOpen]);

  const changeView = (next: string) => calendar.current?.getApi().changeView(next);
  return (
    <section
      data-test-id="task-calendar"
      className="task-calendar flex min-h-0 min-w-0 flex-1 flex-col bg-surface-base"
    >
      <div data-test-id="calendar-toolbar" className="flex min-w-0 flex-wrap items-center gap-2 py-3">
        <div className="flex items-center gap-1">
          <SecondaryButton size="xs" ariaLabel={t("Previous")} onClick={() => calendar.current?.getApi().prev()}>
            <IconChevronLeft size={16} />
          </SecondaryButton>
          <SecondaryButton size="xs" ariaLabel={t("Next")} onClick={() => calendar.current?.getApi().next()}>
            <IconChevronRight size={16} />
          </SecondaryButton>
          <SecondaryButton size="xs" onClick={() => calendar.current?.getApi().today()}>
            {t("Today")}
          </SecondaryButton>
        </div>
        <h2 className={`${phone ? "w-full" : ""} mr-auto min-w-0 break-words text-lg font-semibold`} aria-live="polite">
          {title}
        </h2>
        <ViewToggle
          ariaLabel={t("Calendar")}
          value={view}
          options={[
            { label: t("Month"), value: "dayGridMonth", onSelect: changeView },
            { label: t("Week"), value: "dayGridWeek", onSelect: changeView },
          ]}
        />
        <SecondaryButton
          size="xs"
          testId="calendar-undated-toggle"
          icon={IconCalendarMinus}
          aria-expanded={trayOpen}
          onClick={() => setTrayOpen(!trayOpen)}
        >
          {t("No due date")} · {undated.length}
        </SecondaryButton>
        {canCreate && (
          <PrimaryButton size="xs" icon={IconPlus} onClick={openTaskCreator}>
            {t("Add task")}
          </PrimaryButton>
        )}
      </div>
      <div className="task-calendar-content flex min-h-0 min-w-0 flex-1 gap-3 overflow-x-hidden overflow-y-auto">
        {trayOpen && (
          <aside
            ref={tray}
            data-test-id="calendar-undated-panel"
            className="task-calendar-undated-panel min-w-0 shrink-0 overflow-auto rounded-md border border-surface-outline p-3"
          >
            <h3 className="mb-3 text-sm font-semibold">
              {t("No due date")} · {undated.length}
            </h3>
            {undated.length === 0 && <p className="text-sm text-content-dimmed">{t("No tasks without a due date.")}</p>}
            {undated.map((task) => (
              <div key={task.id} data-undated-task={task.id}>
                <UnstyledButton className="mb-2 block w-full" onClick={() => setSelectedTaskId(task.id)}>
                  <TaskCard task={task} expanded timezone={timezone} />
                </UnstyledButton>
              </div>
            ))}
          </aside>
        )}
        {phone && (
          <div data-test-id="calendar-agenda" className="min-w-0 flex-1">
            {agendaDates.map((date) => {
              const dateKey = toDateWithoutTime(date);
              const datedTasks = tasksByDate.get(dateKey) ?? [];
              const zonedDate = zonedDateTimeToDate(
                { year: date.getFullYear(), month: date.getMonth() + 1, day: date.getDate(), hour: 12, minute: 0 },
                timezone,
              );
              const dateLabel = (
                <FormattedTime
                  time={zonedDate ?? date}
                  format="short-date-with-weekday"
                  {...props.formattedTimePreferences}
                />
              );
              return (
                <div
                  key={dateKey}
                  data-test-id="calendar-agenda-day"
                  data-date={dateKey}
                  className="min-w-0 border-b border-surface-outline py-2"
                >
                  {canCreate ? (
                    <UnstyledButton
                      className="mb-1 rounded text-sm font-semibold text-content-base hover:text-content-accent"
                      onClick={() => setDraft({ dueDate: dueDate(date) })}
                    >
                      {dateLabel}
                    </UnstyledButton>
                  ) : (
                    <div className="mb-1 text-sm font-semibold text-content-base">{dateLabel}</div>
                  )}
                  <div className="flex min-w-0 flex-col gap-1">
                    {datedTasks.map((task) => (
                      <UnstyledButton
                        key={task.id}
                        className="block w-full min-w-0"
                        onClick={() => setSelectedTaskId(task.id)}
                      >
                        <TaskCard task={task} expanded timezone={timezone} />
                      </UnstyledButton>
                    ))}
                  </div>
                </div>
              );
            })}
          </div>
        )}
        <div
          ref={grid}
          data-test-id="calendar-grid-viewport"
          className={`${phone ? "hidden" : ""} min-h-0 min-w-0 flex-1 overflow-auto`}
        >
          <div className="min-w-[680px]">
            <FullCalendar
              ref={calendar}
              plugins={plugins}
              locale={calendarLocale}
              now={today}
              initialDate={today()}
              initialView="dayGridMonth"
              firstDay={1}
              fixedWeekCount={false}
              headerToolbar={false}
              height={view === "dayGridWeek" ? "clamp(25rem, 65vh, 48rem)" : "auto"}
              aspectRatio={1.65}
              dayHeaderFormat={{ weekday: "short" }}
              dayMaxEvents={2}
              views={views}
              datesSet={({ view }) => {
                setTitle(view.title);
                setView(view.type);
                setRange({ start: view.currentStart, end: view.currentEnd });
              }}
              events={events}
              eventOrder="calendarOrder"
              eventOrderStrict
              eventDisplay="block"
              eventInteractive
              eventClass="calendar-event"
              eventInnerClass="calendar-event-inner"
              eventContent={({ event }) => (
                <TaskCard task={event.extendedProps.task} expanded={view === "dayGridWeek"} timezone={timezone} />
              )}
              eventClick={({ event }) => setSelectedTaskId(event.id)}
              dateClick={({ date }) => {
                if (canCreate) setDraft({ dueDate: dueDate(date) });
              }}
              editable={editable}
              eventDurationEditable={false}
              droppable={editable}
              dropAccept="[data-undated-task]"
              drop={({ draggedEl, date }) => {
                const id = draggedEl.dataset.undatedTask;
                if (editable && id) props.onTaskDueDateChange?.(id, dueDate(date));
              }}
              eventDrop={({ event, revert }) => {
                // The task model owns optimistic updates and rollback. Return the grid to its controlled data first.
                const date = event.start;
                revert();
                if (editable && date) props.onTaskDueDateChange?.(event.id, dueDate(date));
              }}
              dayCellTopClass="calendar-date"
              dayCellTopInnerClass={({ isToday }) => (isToday ? "calendar-today" : "")}
              moreLinkClass="calendar-more"
              popoverClass={overflowPopover.popoverClass}
              moreLinkClick={({ jsEvent }) => {
                overflowPopover.setTrigger(jsEvent.currentTarget as HTMLElement);
                return "popover";
              }}
              moreLinkDidMount={({ el }) => {
                el.addEventListener("mousedown", stopDragStart);
                el.addEventListener("touchstart", stopDragStart);
              }}
              moreLinkWillUnmount={({ el }) => {
                el.removeEventListener("mousedown", stopDragStart);
                el.removeEventListener("touchstart", stopDragStart);
              }}
            />
          </div>
        </div>
      </div>
      {draft && canCreate && props.onTaskCreate && (
        <TaskCreationModal
          variant="project"
          isOpen
          onClose={() => setDraft(null)}
          initialDueDate={draft.dueDate}
          milestones={props.milestones}
          currentMilestoneId={props.milestone?.id}
          milestoneReadOnly={Boolean(props.milestone)}
          onMilestoneSearch={props.onMilestoneSearch}
          onCreateTask={props.onTaskCreate}
          assigneePersonSearch={props.assigneePersonSearch}
          richTextHandlers={props.richTextHandlers}
          formattedTimePreferences={props.formattedTimePreferences}
        />
      )}
      <TaskSlideIn
        isOpen={Boolean(selectedTaskId)}
        onClose={() => setSelectedTaskId(null)}
        taskPageProps={taskPageProps}
      />
    </section>
  );
}
