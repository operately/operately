import type { TaskStatusDisplayColor } from "../ApiTypes";
import type { TFunction } from "i18next";
import { useTranslation } from "react-i18next";
import React from "react";
import { IconCheck, IconCircleDashed, IconCircleFilled, IconX } from "../icons";
import { BadgeStatus, StatusBadgeProps } from "./types";
import { StatusSelector } from "../StatusSelector";
import classNames from "../utils/classnames";

export type { BadgeStatus };

export function StatusBadge({
  status,
  hideIcon = false,
  className = "",
  style,
  customLabel,
  testId,
}: StatusBadgeProps) {
  const { t } = useTranslation();

  if (isStatusOption(status)) {
    const option = status;
    const label = customLabel || option.label;

    const iconName = option.buttonIcon ?? option.icon;
    const IconComponent = (iconName && StatusSelector.STATUS_ICON_COMPONENTS[iconName]) || IconCircleDashed;

    const { bgColor, textColor, borderColor } = getStatusOptionBadgeStyles(StatusSelector.displayColor(option));

    return (
      <span
        className={classNames(
          "inline-flex items-center px-2 sm:px-2.5 py-0.5 rounded-full text-[10px] sm:text-xs font-medium whitespace-nowrap border shadow-sm",
          bgColor,
          textColor,
          borderColor,
          className,
        )}
        style={style}
        data-test-id={testId}
      >
        {!hideIcon && <IconComponent size={12} className={classNames("mr-1 flex-shrink-0", textColor)} />}
        {label}
      </span>
    );
  }

  const { bgColor, textColor, borderColor, label } = getStatusProperties(status, t);
  const icon = hideIcon ? null : getStatusIcon(status, textColor);

  return (
    <span
      className={`inline-flex items-center px-2 sm:px-2.5 py-0.5 rounded-full text-[10px] sm:text-xs font-medium whitespace-nowrap ${bgColor} ${textColor} border ${borderColor} shadow-sm ${className}`}
      style={style}
      data-test-id={testId}
    >
      {icon}
      {customLabel || label}
    </span>
  );
}

function isStatusOption(status: StatusBadgeProps["status"]): status is StatusSelector.StatusOption {
  return typeof status === "object" && status !== null && "value" in status;
}

function getStatusOptionBadgeStyles(color: TaskStatusDisplayColor) {
  switch (color) {
    case "orange":
      return {
        bgColor: "bg-orange-50 dark:bg-orange-900/30",
        textColor: StatusSelector.STATUS_COLOR_MAP[color].buttonColorClass,
        borderColor: "border-orange-200 dark:border-orange-800",
      };
    case "yellow":
      return {
        bgColor: "bg-yellow-50 dark:bg-yellow-900/30",
        textColor: StatusSelector.STATUS_COLOR_MAP[color].buttonColorClass,
        borderColor: "border-yellow-200 dark:border-yellow-800",
      };
    case "purple":
      return {
        bgColor: "bg-purple-50 dark:bg-purple-900/30",
        textColor: StatusSelector.STATUS_COLOR_MAP[color].buttonColorClass,
        borderColor: "border-purple-200 dark:border-purple-800",
      };
    case "pink":
      return {
        bgColor: "bg-pink-50 dark:bg-pink-900/30",
        textColor: StatusSelector.STATUS_COLOR_MAP[color].buttonColorClass,
        borderColor: "border-pink-200 dark:border-pink-800",
      };
    case "teal":
      return {
        bgColor: "bg-teal-50 dark:bg-teal-900/30",
        textColor: StatusSelector.STATUS_COLOR_MAP[color].buttonColorClass,
        borderColor: "border-teal-200 dark:border-teal-800",
      };
    case "green":
      return {
        bgColor: "bg-callout-success-bg",
        textColor: "text-callout-success-content",
        borderColor: "border-emerald-200 dark:border-emerald-800",
      };
    case "red":
      return {
        bgColor: "bg-red-50 dark:bg-red-900/30",
        textColor: "text-red-700 dark:text-red-300",
        borderColor: "border-red-200 dark:border-red-800",
      };
    case "blue":
      return {
        bgColor: "bg-blue-50 dark:bg-blue-900/30",
        textColor: "text-blue-700 dark:text-blue-300",
        borderColor: "border-blue-200 dark:border-blue-800",
      };
    default:
      return {
        bgColor: "bg-gray-50 dark:bg-gray-700",
        textColor: "text-gray-700 dark:text-gray-300",
        borderColor: "border-gray-200 dark:border-gray-600",
      };
  }
}

const getStatusProperties = (status: BadgeStatus, t: TFunction) => {
  switch (status) {
    case "on_track":
      return {
        bgColor: "bg-callout-success-bg",
        textColor: "text-callout-success-content",
        dotColor: "bg-callout-success-content",
        borderColor: "border-emerald-200",
        label: t("On track"),
      };
    case "achieved":
      return {
        bgColor: "bg-callout-success-bg",
        textColor: "text-callout-success-content",
        dotColor: "bg-callout-success-content",
        borderColor: "border-emerald-200",
        label: t("Achieved"),
      };
    case "completed":
      return {
        bgColor: "bg-callout-success-bg",
        textColor: "text-callout-success-content",
        dotColor: "bg-callout-success-content",
        borderColor: "border-emerald-200",
        label: t("Completed"),
      };
    case "paused":
      return {
        bgColor: "bg-gray-100 dark:bg-gray-700",
        textColor: "text-gray-700 dark:text-gray-300",
        dotColor: "bg-gray-400 dark:bg-gray-400",
        borderColor: "border-gray-200 dark:border-gray-600",
        label: t("Paused"),
      };
    case "outdated":
      return {
        bgColor: "bg-gray-100 dark:bg-gray-700",
        textColor: "text-gray-700 dark:text-gray-300",
        dotColor: "bg-gray-400 dark:bg-gray-400",
        borderColor: "border-gray-200 dark:border-gray-600",
        label: t("Outdated"),
      };
    case "caution":
      return {
        bgColor: "bg-amber-50 dark:bg-amber-900/30",
        textColor: "text-amber-800 dark:text-amber-300",
        dotColor: "bg-amber-500 dark:bg-amber-400",
        borderColor: "border-amber-200 dark:border-amber-800",
        label: t("Caution"),
      };
    case "off_track":
      return {
        bgColor: "bg-red-50 dark:bg-red-900/30",
        textColor: "text-red-700 dark:text-red-300",
        dotColor: "bg-red-500 dark:bg-red-400",
        borderColor: "border-red-200 dark:border-red-800",
        label: t("Off track"),
      };
    case "missed":
      return {
        bgColor: "bg-red-50 dark:bg-red-900/30",
        textColor: "text-red-700 dark:text-red-300",
        dotColor: "bg-red-500 dark:bg-red-400",
        borderColor: "border-red-200 dark:border-red-800",
        label: t("Missed"),
      };
    case "pending":
      return {
        bgColor: "bg-blue-50 dark:bg-blue-900/30",
        textColor: "text-blue-700 dark:text-blue-300",
        dotColor: "bg-blue-500 dark:bg-blue-400",
        borderColor: "border-blue-200 dark:border-blue-800",
        label: t("Pending", { context: "work status" }),
      };

    default:
      return {
        bgColor: "bg-gray-50 dark:bg-gray-700",
        textColor: "text-gray-700 dark:text-gray-300",
        dotColor: "bg-gray-400 dark:bg-gray-400",
        borderColor: "border-gray-200 dark:border-gray-600",
        label: status,
      };
  }
};

const getStatusIcon = (status: BadgeStatus, textColor: string) => {
  switch (status) {
    case "achieved":
      return <IconCheck size={10} className={`${textColor} mr-1.5 flex-shrink-0`} />;

    case "missed":
      return <IconX size={10} className={`${textColor} mr-1.5 flex-shrink-0`} />;

    case "paused":
      return (
        <svg
          className={`w-2.5 h-2.5 ${textColor} mr-1.5 flex-shrink-0`}
          viewBox="0 0 24 24"
          fill="none"
          xmlns="http://www.w3.org/2000/svg"
        >
          <path
            d="M10 4h-2v16h2V4zM16 4h-2v16h2V4z"
            stroke="currentColor"
            strokeWidth="2"
            strokeLinecap="round"
            strokeLinejoin="round"
          />
        </svg>
      );

    default:
      return <IconCircleFilled size={8} className={`${textColor} mr-1.5 flex-shrink-0`} />;
  }
};
