import { useSyncExternalStore } from "react";

const preferenceKey = "prefer-operately-desktop-links";
const preferenceChanged = "desktop-link-preference-changed";

export function canConfigureDesktopLinks(): boolean {
  return !window.operatelyDesktop && !window.appConfig?.desktop && window.top === window;
}

export function prefersDesktop(): boolean {
  try {
    return window.localStorage.getItem(preferenceKey) === "true";
  } catch {
    return false;
  }
}

export function saveDesktopLinkPreference(openInDesktop: boolean) {
  window.localStorage.setItem(preferenceKey, String(openInDesktop));
  window.dispatchEvent(new Event(preferenceChanged));
}

export function useDesktopLinkPreference() {
  return useSyncExternalStore(subscribe, prefersDesktop);
}

function subscribe(onChange: () => void) {
  window.addEventListener(preferenceChanged, onChange);
  window.addEventListener("storage", onChange);

  return () => {
    window.removeEventListener(preferenceChanged, onChange);
    window.removeEventListener("storage", onChange);
  };
}
