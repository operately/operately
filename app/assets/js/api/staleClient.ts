import i18n from "@/i18n";
import axios, { type AxiosError } from "axios";
import { showErrorToast } from "turboui";

const RELOAD_DELAY_MS = 1000;
const RELOAD_VERSION_STORAGE_KEY = "operately.stale-client-reload-version";
const DYNAMIC_IMPORT_RELOAD_VERSION_STORAGE_KEY = "operately.dynamic-import-reload-version";
const DYNAMIC_IMPORT_FAILURE_PREFIX = "Failed to fetch dynamically imported module: ";
const VERSION_HEADER_NAME = "x-operately-version";

let pendingReload: ReturnType<typeof setTimeout> | null = null;

export function handleStaleClientError(error: unknown) {
  if (!axios.isAxiosError(error)) {
    console.log("handleStaleClientError: not an axios error");
    return;
  }

  const status = error.response?.status;
  if (status !== 404 && status !== 410) {
    console.log("handleStaleClientError: status is not 404 or 410", status);
    return;
  }

  const serverVersion = getVersionHeader(error);
  if (!serverVersion || serverVersion === window.appConfig.version) {
    console.log("handleStaleClientError: no server version or versions match", serverVersion, window.appConfig.version);
    return;
  }
  if (sessionStorage.getItem(RELOAD_VERSION_STORAGE_KEY) === serverVersion) {
    console.log("handleStaleClientError: already reloaded for this version", serverVersion);
    return;
  }

  sessionStorage.setItem(RELOAD_VERSION_STORAGE_KEY, serverVersion);

  showErrorToast(i18n.t("App updated"), i18n.t("This tab is out of date. Reloading to get the latest version..."));

  if (pendingReload) {
    console.log("handleStaleClientError: reload already pending");
    return;
  }

  scheduleReload();
}

export function handleDynamicImportError(error: unknown) {
  if (!(error instanceof TypeError)) return;

  try {
    if (!error.message.startsWith(DYNAMIC_IMPORT_FAILURE_PREFIX)) return;

    const assetUrl = new URL(error.message.slice(DYNAMIC_IMPORT_FAILURE_PREFIX.length));
    if (
      assetUrl.origin !== window.location.origin ||
      !assetUrl.pathname.startsWith("/assets/") ||
      !assetUrl.pathname.endsWith(".js")
    )
      return;

    const version = window.appConfig?.version;
    if (!version || window.navigator.onLine === false) return;
    if (sessionStorage.getItem(DYNAMIC_IMPORT_RELOAD_VERSION_STORAGE_KEY) === version) return;

    sessionStorage.setItem(DYNAMIC_IMPORT_RELOAD_VERSION_STORAGE_KEY, version);
    scheduleReload();
  } catch {
    // Keep the route error page when the URL or session storage is unavailable.
  }
}

function scheduleReload() {
  if (pendingReload) return;

  pendingReload = setTimeout(() => {
    pendingReload = null;
    window.location.reload();
  }, RELOAD_DELAY_MS);
}

function getVersionHeader(error: AxiosError) {
  const headers = error.response?.headers;
  if (!headers) return null;

  if ("get" in headers && typeof headers.get === "function") {
    return headers.get(VERSION_HEADER_NAME) ?? headers.get(VERSION_HEADER_NAME.toLowerCase());
  }

  const value = headers[VERSION_HEADER_NAME] ?? headers[VERSION_HEADER_NAME.toLowerCase()];

  if (Array.isArray(value)) {
    return value[0] ?? null;
  }

  return value ?? null;
}

export function resetStaleClientReloadForTest() {
  if (pendingReload) {
    clearTimeout(pendingReload);
    pendingReload = null;
  }
}
