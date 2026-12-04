import { autoUpdate, computePosition, shift } from "@floating-ui/dom";
import React from "react";

function positionPopover(trigger: HTMLElement, popover: HTMLElement): () => void {
  const reference = {
    getBoundingClientRect: () => {
      const cell = trigger.closest('[role="cell"]') ?? trigger;
      const { left, top } = cell.getBoundingClientRect();
      return new DOMRect(left, top, 0, 0);
    },
    contextElement: trigger,
  };
  let disposed = false;
  const stopUpdating = autoUpdate(reference, popover, () => {
    void computePosition(reference, popover, {
      strategy: "fixed",
      placement: "bottom-start",
      middleware: [shift({ padding: 8, crossAxis: true })],
    }).then(({ x, y }) => {
      if (!disposed) Object.assign(popover.style, { position: "fixed", left: `${x}px`, top: `${y}px` });
    });
  });

  return () => {
    disposed = true;
    stopUpdating();
  };
}

export function useOverflowPopoverPosition() {
  const id = React.useId().replace(/:/g, "");
  const uniqueClass = `task-calendar-popover-${id}`;
  const trigger = React.useRef<HTMLElement | null>(null);

  React.useEffect(() => {
    let activePopover: HTMLElement | null = null;
    let stopPositioning = () => {};

    const syncPopover = () => {
      const popover = document.querySelector<HTMLElement>(`.${uniqueClass}`);
      if (popover === activePopover) return;

      stopPositioning();
      activePopover = popover;
      stopPositioning = popover && trigger.current ? positionPopover(trigger.current, popover) : () => {};
    };

    // FullCalendar portals the dialog to body and has no popover mount hook.
    const observer = new MutationObserver(syncPopover);
    observer.observe(document.body, { childList: true });
    syncPopover();

    return () => {
      observer.disconnect();
      stopPositioning();
    };
  }, [uniqueClass]);

  return {
    popoverClass: `task-calendar-popover ${uniqueClass}`,
    setTrigger: (element: HTMLElement) => {
      trigger.current = element;
    },
  };
}
