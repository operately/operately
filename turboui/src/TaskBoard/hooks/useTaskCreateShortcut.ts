import { useEffect } from "react";
import hotkeys from "hotkeys-js";

interface Options {
  enabled: boolean;
  hotkey?: string;
  isActive: () => boolean;
  onOpen: () => void;
}

export function useTaskCreateShortcut({ enabled, hotkey = "c", isActive, onOpen }: Options) {
  useEffect(() => {
    if (!enabled) return;

    const handleCreate = (event: KeyboardEvent) => {
      const target = event.target;
      if (event.defaultPrevented || event.repeat || event.isComposing) return;
      if (target instanceof HTMLElement && (target.isContentEditable || target.matches("input, textarea, select")))
        return;
      if (!isActive()) return;

      event.preventDefault();
      event.stopImmediatePropagation();
      onOpen();
    };

    hotkeys(hotkey, handleCreate);
    return () => hotkeys.unbind(hotkey, handleCreate);
  }, [enabled, hotkey, isActive, onOpen]);
}
