import type { WorkMapColumn } from "../ApiTypes";
import { mapColumns, type VisibleRow } from "./filterWorkMap";

const primaryColumns: WorkMapColumn[] = ["name", "status", "progress"];

export function tableLayout(width: number, columns: WorkMapColumn[], rows: VisibleRow[]) {
  const phone = width < 640;
  const hasPendingCheckIn = rows.some(
    ({ item, contextOnly }) => !contextOnly && item.state !== "closed" && item.status === "pending",
  );
  const statusWidths = phone ? { compact: 96, wide: 128 } : { compact: 124, wide: 168 };
  const minimums: Record<WorkMapColumn, number> = {
    name: 352,
    status: hasPendingCheckIn ? statusWidths.wide : statusWidths.compact,
    progress: phone ? 80 : 94,
    due_date: 110,
    space: 108,
    champion: 112,
    reviewer: 112,
    next_step: 152,
  };
  const visibleColumns = columnsThatFit(columns, minimums, width);

  // Match the wide layout when there is room. Share the remaining width between
  // flexible detail columns as the table approaches their minimum widths.
  const preferred = {
    ...minimums,
    space: Math.max(minimums.space, width * 0.12),
    champion: Math.max(minimums.champion, width * 0.1),
    reviewer: Math.max(minimums.reviewer, width * 0.1),
    next_step: Math.max(minimums.next_step, width * 0.18),
  };
  const spareWidth = Math.max(0, width - visibleColumns.reduce((sum, column) => sum + minimums[column], 0));
  const extraWanted = visibleColumns.reduce((sum, column) => sum + preferred[column] - minimums[column], 0);
  const share = extraWanted > spareWidth ? spareWidth / extraWanted : 1;
  const widths = { ...minimums };
  for (const column of visibleColumns) {
    widths[column] += (preferred[column] - minimums[column]) * share;
  }

  function canToggle(column: WorkMapColumn) {
    if (column === "name") return false;
    return columns.includes(column)
      ? visibleColumns.includes(column)
      : columnsThatFit([...columns, column], minimums, width).includes(column);
  }

  return { phone, visibleColumns, widths: { ...widths, name: "auto" }, canToggle };
}

function columnsThatFit(columns: WorkMapColumn[], minimums: Record<WorkMapColumn, number>, width: number) {
  // Keep selected primary columns even on a phone, where names can wrap.
  const fitted = new Set(primaryColumns.filter((column) => columns.includes(column)));
  let remaining = width - Array.from(fitted).reduce((sum, column) => sum + minimums[column], 0);

  for (const column of mapColumns) {
    if (fitted.has(column) || !columns.includes(column) || minimums[column] > remaining) continue;
    fitted.add(column);
    remaining -= minimums[column];
  }

  return columns.filter((column) => fitted.has(column));
}
