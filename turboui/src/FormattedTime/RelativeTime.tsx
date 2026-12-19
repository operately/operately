import React from "react";
import { useTranslation } from "react-i18next";

import { formatTime, type TimeFormat } from "../utils/formatting";
import { useRenderInterval } from "./useRenderInterval";
import { useWindowSizeBiggerOrEqualTo } from "../utils/useWindowSizeBreakpoint";
import { Tooltip } from "../Tooltip";

interface RelativeTimeProps {
  time: Date;
  locale: string;
  timezone?: string;
  timeFormat?: TimeFormat;
  compact?: boolean;
}

export default function RelativeTime({
  time,
  locale,
  compact,
  timeFormat,
  timezone = Intl.DateTimeFormat().resolvedOptions().timeZone,
}: RelativeTimeProps): JSX.Element {
  const { t } = useTranslation();
  const currentTime = useRenderInterval(time);
  const isLargeScreen = useWindowSizeBiggerOrEqualTo("sm");

  const diff = currentTime - time.getTime();

  const seconds = Math.floor(diff / 1000);
  const minutes = Math.floor(seconds / 60);
  const hours = Math.floor(minutes / 60);
  const days = Math.floor(hours / 24);
  const weeks = Math.floor(days / 7);
  const months = Math.floor(days / 30);
  const years = Math.floor(days / 365);

  const precision = formatTime(time, locale, timeFormat, {
    timeZone: timezone,
    weekday: "long",
    year: "numeric",
    month: "short",
    day: "numeric",
    hour: "numeric",
    minute: "numeric",
  });

  function formatAgo(count: number, range: Intl.RelativeTimeFormatUnit) {
    if (compact) return new Intl.RelativeTimeFormat(locale, { style: "narrow" }).format(-count, range);
    return t("intlRelativeDateTime", { val: -count, range });
  }

  let label = "";

  if (seconds < 10) {
    label = t("just now");
  } else if (seconds < 60) {
    label = formatAgo(seconds, "second");
  } else if (minutes < 60) {
    const useAbbreviatedMinutes = !compact && !isLargeScreen && locale.toLowerCase().startsWith("en");

    label = useAbbreviatedMinutes ? t("{{count}} min. ago", { count: minutes }) : formatAgo(minutes, "minute");
  } else if (hours < 24) {
    label = formatAgo(hours, "hour");
  } else if (days < 7) {
    label = formatAgo(days, "day");
  } else if (days < 30) {
    label = formatAgo(weeks, "week");
  } else if (months < 12) {
    label = formatAgo(months, "month");
  } else {
    label = formatAgo(years, "year");
  }

  return (
    <Tooltip content={precision} size="sm" delayDuration={600}>
      <span className="cursor-default">{label}</span>
    </Tooltip>
  );
}
