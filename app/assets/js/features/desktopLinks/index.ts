import React from "react";
import { useLocation } from "react-router";
import { internalReturnPath } from "@/routes/paths";

const recipientParam = "desktop_recipient";
const preferenceKey = "prefer-operately-desktop-links";
const nonPagePaths =
  /^\/(?:accounts|analytics|api|blobs|desktop|dev|log_in|log_out|media|oauth|sign_up|webhooks)(?:\/|$)/;

export function desktopDestination(path: string) {
  const target = path.startsWith("/log_in?")
    ? new URLSearchParams(path.slice("/log_in?".length)).get("redirect_to")
    : path;

  const safeTarget = internalReturnPath(target);
  if (!safeTarget || safeTarget.length > 4096) return null;

  const hashIndex = safeTarget.indexOf("#");
  const withoutHash = hashIndex === -1 ? safeTarget : safeTarget.slice(0, hashIndex);
  const fragment = hashIndex === -1 ? "" : safeTarget.slice(hashIndex);
  const queryIndex = withoutHash.indexOf("?");
  const route = queryIndex === -1 ? withoutHash : withoutHash.slice(0, queryIndex);
  const query = queryIndex === -1 ? "" : withoutHash.slice(queryIndex + 1);
  if (nonPagePaths.test(route)) return null;

  // Keep the destination's existing encoding, ordering, and fragment for notification verification.
  const recipient = new URLSearchParams(query).get(recipientParam);
  const remaining = query
    .split("&")
    .filter((part) => !part.startsWith(recipientParam + "="))
    .join("&");
  return { path: route + (remaining ? "?" + remaining : "") + fragment, recipient };
}

export function desktopLinkUrl(origin: string, browserPath: string): string | null {
  const destination = desktopDestination(browserPath);
  if (!destination) return null;

  const params = new URLSearchParams({ origin, destination: destination.path });
  if (destination.recipient) params.set("recipient", destination.recipient);
  return "operately://open?" + params.toString();
}

export function shouldOpenOnEntry(referrer: string, origin: string, navigationType: string | undefined) {
  return navigationType === "navigate" && (!referrer || new URL(referrer).origin !== origin);
}

function prefersDesktop(): boolean {
  try {
    return window.localStorage.getItem(preferenceKey) === "true";
  } catch {
    return false;
  }
}

function tryOpening(url: string) {
  try {
    window.location.assign(url);
  } catch {
    // The browser keeps the current page available if external protocol navigation is blocked.
  }
}

export function openDesktopOnEntry() {
  if (window.operatelyDesktop || window.appConfig.desktop || window.top !== window || !prefersDesktop()) return;

  const { origin, pathname, search, hash } = window.location;
  const navigation = performance.getEntriesByType("navigation")[0] as PerformanceNavigationTiming | undefined;
  if (!shouldOpenOnEntry(document.referrer, origin, navigation?.type)) return;

  const url = desktopLinkUrl(origin, pathname + search + hash);
  if (url) tryOpening(url);
}

export function useBrowserDesktopLinks() {
  const { pathname, search, hash } = useLocation();
  const [alwaysOpen, setAlwaysOpen] = React.useState(prefersDesktop);
  const url =
    !window.operatelyDesktop && !window.appConfig?.desktop && window.top === window
      ? desktopLinkUrl(window.location.origin, pathname + search + hash)
      : null;

  if (!url) return undefined;
  return {
    alwaysOpen,
    onOpen: () => tryOpening(url),
    onTogglePreference: () => {
      try {
        window.localStorage.setItem(preferenceKey, String(!alwaysOpen));
        setAlwaysOpen(!alwaysOpen);
      } catch {
        // The explicit open action also works when the browser disables local storage.
      }
    },
  };
}
