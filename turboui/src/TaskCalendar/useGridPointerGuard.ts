import { useLayoutEffect, useRef } from "react";

const rowSelector = '[role="row"]';
const rowGroupSelector = '[role="rowgroup"]';

export function useGridPointerGuard() {
  const viewport = useRef<HTMLDivElement>(null);

  useLayoutEffect(() => {
    const grid = viewport.current;
    if (!grid || typeof ResizeObserver === "undefined") return;

    let observedRows = new Set<Element>();
    const measuredRows = new WeakSet<Element>();
    const resizeObserver = new ResizeObserver((entries) => {
      for (const { target, contentRect } of entries) {
        if (contentRect.height > 0) measuredRows.add(target);
        else measuredRows.delete(target);
      }
    });

    const observeRows = () => {
      const rows = new Set(Array.from(grid.querySelectorAll(`${rowGroupSelector} > ${rowSelector}`)));
      for (const element of observedRows) {
        if (!rows.has(element)) {
          resizeObserver.unobserve(element);
          measuredRows.delete(element);
        }
      }
      for (const element of rows) {
        if (!observedRows.has(element)) resizeObserver.observe(element, { box: "border-box" });
      }
      observedRows = rows;
    };

    const guardPointerStart = (event: Event) => {
      const target = event.target;
      if (!(target instanceof Element)) return;
      const group = target.closest(rowGroupSelector);
      if (!group || !grid.contains(group)) return;

      // FullCalendar's hit testing adds up row heights from its ResizeObserver.
      // Ignore bare backgrounds and wait for every new row in the group to be measured.
      const hasUnmeasuredRow = Array.from(group.children).some(
        (element) => element.matches(rowSelector) && !measuredRows.has(element),
      );
      if (target.matches(`${rowGroupSelector}, ${rowSelector}`) || hasUnmeasuredRow) event.stopPropagation();
    };

    const mutationObserver = new MutationObserver(observeRows);
    mutationObserver.observe(grid, { childList: true, subtree: true });
    observeRows();
    grid.addEventListener("mousedown", guardPointerStart, true);
    grid.addEventListener("touchstart", guardPointerStart, { capture: true, passive: true });
    return () => {
      mutationObserver.disconnect();
      resizeObserver.disconnect();
      grid.removeEventListener("mousedown", guardPointerStart, true);
      grid.removeEventListener("touchstart", guardPointerStart, true);
    };
  }, []);

  return viewport;
}
