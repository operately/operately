import React from "react";
import { useTaskCreateShortcut } from "./useTaskCreateShortcut";
import { InlineTaskCreatorHandle } from "../components/InlineTaskCreator";

export interface UseInlineTaskCreatorOptions {
  enabled?: boolean;
  hotkey?: string; // default: 'c'
  requireHover?: boolean; // default: true
  onOpen?: () => void;
  isActive?: () => boolean;
}

export function useInlineTaskCreator(options: UseInlineTaskCreatorOptions = {}) {
  const { enabled = true, hotkey = "c", requireHover = true, onOpen, isActive } = options;

  const [open, setOpen] = React.useState(false);
  const creatorRef = React.useRef<InlineTaskCreatorHandle | null>(null);
  const isHoveredRef = React.useRef(false);
  const requireHoverRef = React.useRef(requireHover);

  React.useEffect(() => {
    requireHoverRef.current = requireHover;
    if (requireHover) {
      isHoveredRef.current = false;
    } else {
      isHoveredRef.current = true;
    }
  }, [requireHover]);

  const focusCreator = React.useCallback(() => {
    creatorRef.current?.focus();
  }, []);

  const openCreator = React.useCallback(() => {
    if (!enabled) return;
    onOpen?.();
    setOpen(true);
    setTimeout(() => focusCreator(), 0);
  }, [enabled, focusCreator, onOpen]);

  const closeCreator = React.useCallback(() => setOpen(false), []);

  const hoverBind = React.useMemo(() => {
    const enter = () => {
      isHoveredRef.current = true;
    };

    const leave = () => {
      isHoveredRef.current = requireHoverRef.current ? false : true;
    };

    return { onMouseEnter: enter, onMouseLeave: leave };
  }, []);

  useTaskCreateShortcut({
    enabled,
    hotkey,
    isActive: () => !requireHover || isHoveredRef.current || Boolean(isActive?.()),
    onOpen: openCreator,
  });

  return { open, openCreator, closeCreator, focusCreator, creatorRef, hoverBind } as const;
}
