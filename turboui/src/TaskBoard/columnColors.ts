import type { TaskStatusDisplayColor } from "../ApiTypes";

export type ColumnColorMode = "vivid" | "soft" | "bordered" | "none";

export interface ColumnColorsPreference {
  value: ColumnColorMode;
  onChange: (mode: ColumnColorMode) => void;
}

const neutralColumn = "bg-surface-dimmed dark:border dark:border-stroke-base";

const columnColors = {
  gray: {
    vivid: "bg-gray-200 dark:bg-gray-800",
    soft: neutralColumn,
    bordered: "bg-surface-dimmed ring-1 ring-inset ring-gray-400 dark:ring-gray-600",
  },
  blue: {
    vivid: "bg-blue-200 dark:bg-blue-900",
    soft: "bg-blue-50 dark:bg-blue-950/40",
    bordered: "bg-surface-dimmed ring-1 ring-inset ring-blue-400 dark:ring-blue-700",
  },
  green: {
    vivid: "bg-emerald-200 dark:bg-emerald-900",
    soft: "bg-emerald-50 dark:bg-emerald-950/40",
    bordered: "bg-surface-dimmed ring-1 ring-inset ring-emerald-400 dark:ring-emerald-700",
  },
  red: {
    vivid: "bg-red-200 dark:bg-red-900",
    soft: "bg-red-50 dark:bg-red-950/40",
    bordered: "bg-surface-dimmed ring-1 ring-inset ring-red-400 dark:ring-red-700",
  },
  orange: {
    vivid: "bg-orange-200 dark:bg-orange-900",
    soft: "bg-orange-50 dark:bg-orange-950/40",
    bordered: "bg-surface-dimmed ring-1 ring-inset ring-orange-400 dark:ring-orange-700",
  },
  yellow: {
    vivid: "bg-yellow-200 dark:bg-yellow-900",
    soft: "bg-yellow-50 dark:bg-yellow-950/40",
    bordered: "bg-surface-dimmed ring-1 ring-inset ring-yellow-400 dark:ring-yellow-700",
  },
  purple: {
    vivid: "bg-purple-200 dark:bg-purple-900",
    soft: "bg-purple-50 dark:bg-purple-950/40",
    bordered: "bg-surface-dimmed ring-1 ring-inset ring-purple-400 dark:ring-purple-700",
  },
  pink: {
    vivid: "bg-pink-200 dark:bg-pink-900",
    soft: "bg-pink-50 dark:bg-pink-950/40",
    bordered: "bg-surface-dimmed ring-1 ring-inset ring-pink-400 dark:ring-pink-700",
  },
  teal: {
    vivid: "bg-teal-200 dark:bg-teal-900",
    soft: "bg-teal-50 dark:bg-teal-950/40",
    bordered: "bg-surface-dimmed ring-1 ring-inset ring-teal-400 dark:ring-teal-700",
  },
} satisfies Record<TaskStatusDisplayColor, Record<Exclude<ColumnColorMode, "none">, string>>;

export function columnColorClass(color: TaskStatusDisplayColor, mode: ColumnColorMode): string {
  return mode === "none" ? neutralColumn : columnColors[color][mode];
}
