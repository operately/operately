import React from "react";
import type { FormattedTimePreferences } from "../FormattedTime";
import type { GetTaskPageProps, TaskSlideInContext } from "../TaskBoard/KanbanView/types";

export interface TaskCalendarProps extends TaskSlideInContext {
  canEdit: boolean;
  getTaskPageProps: GetTaskPageProps;
  formattedTimePreferences: FormattedTimePreferences;
}

const Calendar = React.lazy(() => import("./Calendar").then(({ Calendar }) => ({ default: Calendar })));

export function TaskCalendar(props: TaskCalendarProps) {
  return (
    <React.Suspense fallback={null}>
      <Calendar {...props} />
    </React.Suspense>
  );
}
