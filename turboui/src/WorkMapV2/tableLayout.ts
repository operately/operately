import type { WorkMapColumn } from "../ApiTypes";
import { mapColumns, type VisibleRow } from "./filterWorkMap";

const primaryColumns: WorkMapColumn[] = ["name", "status", "progress"];

export function tableLayout(width: number, columns: WorkMapColumn[], rows: VisibleRow[], completedOnly = false) {
  const phone = width < 640;
  const hasPendingCheckIn = rows.some(
    ({ item, contextOnly }) => !contextOnly && item.state !== "closed" && item.status === "pending",
  );
  const statusWidths = phone ? { compact: 96, wide: width < 360 ? 96 : 128 } : { compact: 124, wide: 168 };
  const progressWidth = phone ? 80 : 94;
  // Names can wrap on phones. Leave room for the default Status and Progress columns.
  const nameWidth = phone ? Math.max(112, Math.min(352, width - statusWidths.wide - progressWidth)) : 352;
  const minimums: Record<WorkMapColumn, number> = {
    name: nameWidth,
    status: hasPendingCheckIn ? statusWidths.wide : statusWidths.compact,
    progress: progressWidth,
    due_date: 110,
    space: 108,
    champion: 112,
    reviewer: 112,
    next_step: 152,
    last_check_in_date: 144,
  };
  // These fields are empty on closed rows. Keep the selection intact when the filter changes.
  const availableColumns = mapColumns.filter(
    (column) => !completedOnly || (column !== "progress" && column !== "next_step"),
  );
  const fit = (selected: WorkMapColumn[]) =>
    columnsThatFit(
      selected.filter((c) => availableColumns.includes(c)),
      minimums,
      width,
    );
  const visibleColumns = fit(columns);
  const defaultOrder = mapColumns.filter((column) => columns.includes(column));
  const usesDefaultOrder = columns.every((column, index) => column === defaultOrder[index]);

  // Match the wide layout when there is room. Share the remaining width between
  // flexible detail columns as the table approaches their minimum widths.
  const preferred = {
    ...minimums,
    status: completedOnly && !phone ? 161 : minimums.status,
    due_date: completedOnly ? 156 : minimums.due_date,
    space: Math.max(minimums.space, width * (completedOnly ? 0.133 : 0.12)),
    champion: Math.max(minimums.champion, width * (completedOnly ? 0.144 : 0.1)),
    reviewer: Math.max(154, width * 0.11),
    next_step: Math.max(minimums.next_step, width * 0.18),
  };
  const spareWidth = Math.max(0, width - visibleColumns.reduce((sum, column) => sum + minimums[column], 0));
  const extraWanted = visibleColumns.reduce((sum, column) => sum + preferred[column] - minimums[column], 0);
  const share = extraWanted > spareWidth ? spareWidth / extraWanted : 1;
  const widths = { ...minimums };
  for (const column of visibleColumns) {
    widths[column] += (preferred[column] - minimums[column]) * share;
  }

  function showColumn(column: WorkMapColumn, replacing?: WorkMapColumn) {
    if (!replacing && columns.includes(column)) return undefined;

    const remaining = columns.filter((c) => c !== column && c !== replacing);
    let selected = [...remaining, column];
    if (replacing) {
      // Keep the requested column ahead of temporarily hidden selections after a swap.
      const shown = remaining.filter((c) => visibleColumns.includes(c));
      const hidden = remaining.filter((c) => !visibleColumns.includes(c));
      selected = [...shown, column, ...hidden];
    } else if (usesDefaultOrder) {
      selected = mapColumns.filter((c) => selected.includes(c));
    }
    const shown = fit(selected);
    // Adding a column must keep every visible column except the one the user chose to replace.
    if (shown.includes(column) && visibleColumns.every((c) => c === replacing || shown.includes(c))) {
      return selected;
    }
    return undefined;
  }

  return { phone, availableColumns, visibleColumns, widths: { ...widths, name: "auto" }, showColumn };
}

function columnsThatFit(columns: WorkMapColumn[], minimums: Record<WorkMapColumn, number>, width: number) {
  // Keep selected primary columns even on a phone, where names can wrap.
  const fitted = new Set(primaryColumns.filter((column) => columns.includes(column)));
  let remaining = width - Array.from(fitted).reduce((sum, column) => sum + minimums[column], 0);

  for (const column of columns) {
    if (fitted.has(column) || minimums[column] > remaining) continue;
    fitted.add(column);
    remaining -= minimums[column];
  }

  return mapColumns.filter((column) => fitted.has(column));
}
