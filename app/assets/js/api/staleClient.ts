import i18n from "i18next";
import axios, { type AxiosError } from "axios";
import { showErrorToast } from "turboui";

const RELOAD_DELAY_MS = 1000;
const RELOAD_VERSION_STORAGE_KEY = "operately.stale-client-reload-version";
const DYNAMIC_IMPORT_RELOAD_VERSION_STORAGE_KEY = "operately.dynamic-import-reload-version";
const VERSION_HEADER_NAME = "x-operately-version";

const dynamicImportErrors = new WeakSet<Error>();
let pendingReload: ReturnType<typeof setTimeout> | null = null;
let checkingVersion = false;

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

export function recordDynamicImportError({ payload }: VitePreloadErrorEvent) {
  if (payload instanceof Error) dynamicImportErrors.add(payload);
}

export async function handleDynamicImportError(error: unknown) {
  // Only recover Vite failures reported by an active route or language selection.
  if (!(error instanceof Error) || !dynamicImportErrors.has(error)) return;
  if (checkingVersion || pendingReload) return;

  const clientVersion = window.appConfig?.version;
  if (!clientVersion || window.navigator.onLine === false) return;

  const reloadKey = `${DYNAMIC_IMPORT_RELOAD_VERSION_STORAGE_KEY}:${clientVersion}`;
  checkingVersion = true;

  try {
    if (sessionStorage.getItem(reloadKey)) return;

    const response = await window.fetch("/health", { method: "HEAD", cache: "no-store" });
    const serverVersion = response.headers.get(VERSION_HEADER_NAME);
    if (!response.ok || !serverVersion || serverVersion === clientVersion) return;

    sessionStorage.setItem(reloadKey, serverVersion);
    scheduleReload();
  } catch {
    // Keep the fallback when the version check or session storage is unavailable.
  } finally {
    checkingVersion = false;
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
