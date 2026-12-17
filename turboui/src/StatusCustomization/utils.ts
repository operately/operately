import type { StatusSelector } from "../StatusSelector";

export type StatusAppearance = Pick<StatusSelector.StatusOption, "color" | "icon" | "closed" | "displayColor">;

export const STATUS_TYPES = {
  gray: { color: "gray", icon: "circleDashed", closed: false },
  blue: { color: "blue", icon: "circleDot", closed: false },
  green: { color: "green", icon: "circleCheck", closed: true },
  red: { color: "red", icon: "circleX", closed: true },
} satisfies Record<StatusSelector.StatusColorName, StatusAppearance>;

export function getStatusAppearance(status?: Partial<StatusAppearance>): StatusAppearance {
  const preset = STATUS_TYPES[status?.color ?? "gray"];
  return { ...preset, closed: status?.closed ?? preset.closed, displayColor: status?.displayColor };
}

/**
 * Generates a status value from a label by converting to lowercase and replacing spaces with underscores.
 * @returns The generated value (e.g., "In Progress" -> "in_progress")
 */
export function generateStatusValueFromLabel(label: string): string {
  return label.toLowerCase().replace(/\s+/g, "_");
}

export const generateId = () =>
  typeof crypto !== "undefined" && "randomUUID" in crypto
    ? crypto.randomUUID()
    : `status-${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 7)}`;

export const buildStatus = (
  status?: Partial<StatusSelector.StatusOption>,
  index?: number,
  isNew?: boolean,
): StatusSelector.StatusOption => {
  return {
    id: status?.id ?? generateId(),
    value: status?.value ?? "",
    label: status?.label ?? "",
    ...getStatusAppearance(status),
    index: status?.index ?? index ?? 0,
    isNew: status?.isNew ?? isNew ?? false,
  };
};
