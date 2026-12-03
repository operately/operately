import React from "react";
import type { FormattedTimePreferences } from "../FormattedTime";
import type { BoardTaskSlideInProps } from "../TaskBoard/hooks/useBoardTaskSlideIn";

export interface TaskCalendarProps extends BoardTaskSlideInProps {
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
