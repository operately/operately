import { useSyncExternalStore } from "react";

const preferenceKey = "prefer-operately-desktop-links";
const preferenceChanged = "desktop-link-preference-changed";

export type DesktopLinkPreference = boolean | "pending";

export function canConfigureDesktopLinks(): boolean {
  return !window.operatelyDesktop && !window.appConfig?.desktop && window.top === window;
}

export function getDesktopLinkPreference(): DesktopLinkPreference | null | undefined {
  try {
    const saved = window.localStorage.getItem(preferenceKey);
    if (saved === "true") return true;
    if (saved === "false") return false;
    if (saved === "pending") return "pending";
    return null;
  } catch {
    return undefined;
  }
}

export function saveDesktopLinkPreference(preference: DesktopLinkPreference) {
  window.localStorage.setItem(preferenceKey, String(preference));
  window.dispatchEvent(new Event(preferenceChanged));
}

export function useDesktopLinkPreference() {
  return useSyncExternalStore(subscribe, getDesktopLinkPreference);
}

function subscribe(onChange: () => void) {
  window.addEventListener(preferenceChanged, onChange);
  window.addEventListener("storage", onChange);

  return () => {
    window.removeEventListener(preferenceChanged, onChange);
    window.removeEventListener("storage", onChange);
  };
}
