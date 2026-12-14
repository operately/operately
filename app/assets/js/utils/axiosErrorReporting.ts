import * as Sentry from "@sentry/react";
import axios, { AxiosError, AxiosInstance, AxiosResponse } from "axios";
import { isInvalidInviteLinkDomainsError } from "@/models/invitations/inviteLinkDomainError";

const instrumentedClients = new WeakSet<AxiosInstance>();

// 401/403: auth/permission denials (expected app flow)
// 404: missing resource (already excluded)
// 410: stale-client version mismatch reload flow
const IGNORED_AXIOS_STATUSES = new Set([401, 403, 404, 410]);

export function installSentryAxiosInterceptor(client: AxiosInstance): AxiosInstance {
  if (instrumentedClients.has(client)) {
    return client;
  }

  client.interceptors.response.use(
    (response: AxiosResponse) => response,
    (error: unknown) => {
      if (shouldCaptureAxiosError(error)) {
        captureAxiosError(error);
      }

      return Promise.reject(error);
    },
  );

  instrumentedClients.add(client);
  return client;
}

export function createSentryAxiosClient(): AxiosInstance {
  const client = axios.create();
  return installSentryAxiosInterceptor(client);
}

export function filterExpectedRequestErrors(
  event: Sentry.ErrorEvent,
  hint: Sentry.EventHint,
): Sentry.ErrorEvent | null {
  return isExpectedRequestError(hint.originalException) ? null : event;
}

function shouldCaptureAxiosError(error: unknown): boolean {
  return isSentryEnabled() && !isExpectedRequestError(error);
}

function isExpectedRequestError(error: unknown): boolean {
  if (axios.isCancel(error) || isInvalidInviteLinkDomainsError(error)) {
    return true;
  }

  if (!axios.isAxiosError(error)) {
    return false;
  }

  if (!error.response) {
    return isHiddenSignInThemeAbort(error);
  }

  const { status, data } = error.response;

  // The server reports the original exception with its database stack.
  if (status === 503 && data?.code === "database_connection_queue_timeout") {
    return true;
  }

  return IGNORED_AXIOS_STATUSES.has(status);
}

function isHiddenSignInThemeAbort(error: AxiosError): boolean {
  return (
    error.code === AxiosError.ECONNABORTED &&
    error.message === "Request aborted" &&
    error.config?.method === "get" &&
    error.config.url === "/api/v2/get_theme" &&
    error.config.timeout === 0 &&
    typeof window !== "undefined" &&
    window.navigator.onLine &&
    window.document.visibilityState === "hidden" &&
    window.location.pathname === "/log_in"
  );
}

function captureAxiosError(error: unknown) {
  if (!axios.isAxiosError(error)) {
    Sentry.captureException(error);
    return;
  }

  Sentry.captureException(error, {
    tags: {
      source: "axios",
      handled: "true",
    },
    extra: {
      method: error.config?.method,
      url: error.config?.url,
      status: error.response?.status,
      code: error.code,
      timeout: error.config?.timeout,
      signalAborted: error.config?.signal?.aborted,
      online: window.navigator.onLine,
      visibilityState: window.document.visibilityState,
    },
  });
}

function isSentryEnabled(): boolean {
  if (typeof window === "undefined") {
    return false;
  }

  return window.appConfig?.sentry?.enabled === true;
}
