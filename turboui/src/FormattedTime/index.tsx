import { formatDate } from "../utils/formatting";
import React from "react";
import { match } from "ts-pattern";

import "../i18n";
import * as Time from "../utils/time";
import { dateInTimezone } from "../utils/timezone";
import LongDate from "./LongDate";
import RelativeTime from "./RelativeTime";
import RelativeTimeOrDate from "./RelativeTimeOrDate";
import RelativeWeekdayOrDate from "./RelativeWeekdayOrDate";
import ShortDate from "./ShortDate";
import ShortDateWithWeekday from "./ShortDateWithWeekday";
import TimeOnly from "./TimeOnly";
import type { FormattedTimePreferences } from "./types";

export type { FormattedTimePreferences } from "./types";
export { defaultFormattedTimePreferences } from "./types";

export type Format =
  | "relative"
  | "relative-compact"
  | "short-date"
  | "short-date-with-weekday"
  | "time-only"
  | "relative-weekday-or-date"
  | "long-month-date"
  | "month"
  | "long-date"
  | "relative-time-or-date";

//
// Formats:
//
// relative-compact: "just now", "5m ago"
// relative: "just now", "5 minutes ago"
// relative-time-or-date: "just now", "5 minutes ago", "1 hour ago", "Yesterday", "Wed, Sep 18"
// relative-weekday-or-date: "Today", "Yesterday", "Mon", "Apr 5"
// short-date: "Apr 5", "Apr 5, 2021"
// short-date-with-weekday: "Mon, Apr 5", "Mon, Apr 5, 2021"
// time-only: "5:00pm"
// long-date: "April 5, 2021"
//

export interface FormattedTimeProps extends FormattedTimePreferences {
  time: string | Date;
  format: Format;
  withYear?: boolean;
}

export function FormattedTime(props: FormattedTimeProps): JSX.Element {
  const { locale, timezone, timeFormat, time, format } = props;

  const parsedTime = match(format)
    .with("relative", "relative-compact", () => Time.parse(time))
    .with("time-only", () => Time.parse(time))
    .with("relative-time-or-date", () => Time.parse(time))
    .otherwise(() => Time.parseDate(time));

  if (!parsedTime) throw new Error("Invalid date " + time);

  switch (format) {
    case "relative":
    case "relative-compact":
      return (
        <RelativeTime
          time={parsedTime}
          locale={locale}
          timezone={timezone}
          timeFormat={timeFormat}
          compact={format === "relative-compact"}
        />
      );
    case "relative-time-or-date":
      return <RelativeTimeOrDate time={parsedTime} locale={locale} timezone={timezone} />;
  }

  const localizedTime = dateInTimezone(parsedTime, timezone);

  switch (format) {
    case "month":
    case "long-month-date":
      return (
        <>
          {formatDate(localizedTime, locale, {
            month: "long",
            day: format === "month" ? undefined : "numeric",
            year: Time.isCurrentYear(parsedTime, timezone) ? undefined : "numeric",
          })}
        </>
      );
    case "relative-weekday-or-date":
      return <RelativeWeekdayOrDate time={localizedTime} locale={locale} />;
    case "short-date":
      return <ShortDate time={localizedTime} weekday={false} locale={locale} withYear={props.withYear} />;
    case "short-date-with-weekday":
      return <ShortDateWithWeekday time={localizedTime} locale={locale} />;
    case "time-only":
      return <TimeOnly time={localizedTime} locale={locale} timeFormat={timeFormat} />;
    case "long-date":
      return <LongDate time={localizedTime} locale={locale} />;
    default:
      throw new Error(`Unknown format ${format}`);
  }
}

export default FormattedTime;
