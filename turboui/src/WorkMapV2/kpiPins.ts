import type { WorkMapKpi } from "../ApiTypes";
import { compareIds } from "../utils/ids";

export type KpiPinChange =
  { action: "pin" | "unpin"; kpi: WorkMapKpi } | { action: "move"; kpi: WorkMapKpi; index: number };

// Edits express the intended state so they can be replayed after an earlier save fails.
export function applyKpiPinChange(pins: WorkMapKpi[], change: KpiPinChange): WorkMapKpi[] {
  const index = pins.findIndex((pin) => compareIds(pin.id, change.kpi.id));
  if (change.action === "pin") return index < 0 ? [...pins, change.kpi] : pins;
  if (index < 0) return pins;

  const next = pins.slice();
  const [pin] = next.splice(index, 1);
  if (change.action === "move" && pin) next.splice(change.index, 0, pin);
  return next;
}
