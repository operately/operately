import { useContext, useState } from "react";
import { useLocation } from "react-router";
import { internalReturnPath } from "@/routes/paths";
import { navigateTo } from "@/utils/navigateTo";
import { DesktopLinkLandingPage } from "./landingPage";
import {
  canConfigureDesktopLinks,
  getDesktopLinkPreference,
  saveDesktopLinkPreference,
  useDesktopLinkPreference,
} from "./preference";

const nonPagePaths =
  /^\/(?:accounts|analytics|api|blobs|cli-login|desktop|dev|forgot-password|join|log_in|log_out|media|oauth|reset-password|setup|sign_up|webhooks)(?:\/|$)/;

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
  const params = new URLSearchParams(query);
  const recipientParam = params.has("r") ? "r" : "desktop_recipient";
  const recipient = params.get(recipientParam);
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

function tryOpening(url: string) {
  try {
    navigateTo(url);
  } catch {
    // The browser keeps the current page available if external protocol navigation is blocked.
  }
}

export function openDesktopOnEntry() {
  if (!canConfigureDesktopLinks() || getDesktopLinkPreference() !== true || !isExternalEntry()) return;

  const { origin, pathname, search, hash } = window.location;
  const url = desktopLinkUrl(origin, pathname + search + hash);
  if (url) tryOpening(url);
}

function isExternalEntry(): boolean {
  const navigation = performance.getEntriesByType?.("navigation")[0] as PerformanceNavigationTiming | undefined;
  return shouldOpenOnEntry(document.referrer, window.location.origin, navigation?.type);
}

function useDesktopLinkUrl() {
  const { pathname, search, hash } = useLocation();
  return canConfigureDesktopLinks() ? desktopLinkUrl(window.location.origin, pathname + search + hash) : null;
}

function rememberChoice(openInDesktop: boolean) {
  try {
    saveDesktopLinkPreference(openInDesktop);
  } catch {
    // The current page and explicit open action remain available without browser storage.
  }
}

export function useBrowserDesktopLinks() {
  const alwaysOpen = useDesktopLinkPreference() === true;
  const url = useDesktopLinkUrl();

  if (!url) return undefined;
  return {
    alwaysOpen,
    onOpen: () => tryOpening(url),
    onTogglePreference: () => rememberChoice(!alwaysOpen),
  };
}

export function useDesktopLinkPrompt() {
  const preference = useDesktopLinkPreference();
  const url = useDesktopLinkUrl();
  const { key } = useLocation();
  const getLandingKey = useContext(DesktopLinkLandingPage);
  const [dismissed, setDismissed] = useState(false);

  if (dismissed || preference !== null || !url) return undefined;
  if (key !== getLandingKey?.() || !isExternalEntry()) return undefined;
  if (/Android|iPhone|iPad|iPod/i.test(navigator.userAgent)) return undefined;

  return {
    onOpenDesktop: () => {
      rememberChoice(true);
      setDismissed(true);
      tryOpening(url);
    },
    onKeepBrowser: () => {
      rememberChoice(false);
      setDismissed(true);
    },
  };
}
