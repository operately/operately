import { useSyncExternalStore } from "react";

const preferenceKey = "prefer-operately-desktop-links";
const preferenceChanged = "desktop-link-preference-changed";

export function canConfigureDesktopLinks(): boolean {
  return (
    window.appConfig?.desktopLinksEnabled === true &&
    !window.operatelyDesktop &&
    !window.appConfig.desktop &&
    window.top === window
  );
}

export function getDesktopLinkPreference(): boolean | null | undefined {
  try {
    const saved = window.localStorage.getItem(preferenceKey);
    if (saved === "true") return true;
    if (saved === "false") return false;
    return null;
  } catch {
    return undefined;
  }
}

export function saveDesktopLinkPreference(openInDesktop: boolean) {
  window.localStorage.setItem(preferenceKey, String(openInDesktop));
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
