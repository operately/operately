import { internalReturnPath } from "./paths";
import { disablePreloading } from "./preloading/preloadSession";
import { beginLogoutTransition } from "./logoutTransition";
import { queryClient } from "@/api/queryClient";
import { navigateTo } from "@/utils/navigateTo";

import { resetAnalytics } from "@/analytics/session";
import { teardownApplication } from "@/applicationTeardown";

type LogOutResult = "success" | "failure";
type LogInResult = "success" | "failure";

export async function logOut(): Promise<LogOutResult> {
  return (await endSession()) ? "success" : "failure";
}

async function endSession() {
  const res = await fetch("/accounts/log_out", { method: "DELETE", headers: autheaders() });

  if (res.status !== 200) {
    return null;
  }

  resetAnalytics();
  disablePreloading();
  beginLogoutTransition();
  teardownApplication();
  queryClient.clear();

  return res;
}

export async function logOutAndRedirect() {
  const response = await endSession();
  if (!response) return;

  const body = await response.json().catch(() => null);
  navigateTo(typeof body?.redirect_url === "string" ? body.redirect_url : "/");
}

interface LogInOptions {
  redirectTo?: string | null;
  skipRedirect?: boolean;
  onSuccess?: () => void | Promise<void>;
}

export async function logIn(email: string, password: string, options: LogInOptions = {}): Promise<LogInResult> {
  const { redirectTo = null, skipRedirect = false, onSuccess } = options;
  const data = { email, password };

  const res = await fetch("/accounts/log_in", { method: "POST", headers: autheaders(), body: JSON.stringify(data) });

  if (res.status === 200) {
    disablePreloading();
    queryClient.clear();

    if (onSuccess) {
      await onSuccess();
    }

    if (!skipRedirect) {
      if (redirectTo) {
        window.location.href = internalReturnPath(redirectTo) || "/";
      } else if (res.redirected) {
        window.location.href = res.url;
      } else {
        window.location.href = "/";
      }
    }

    return "success";
  } else {
    return "failure";
  }
}

function autheaders(): HeadersInit {
  const csrfToken = document.querySelector<HTMLMetaElement>("meta[name=csrf-token]")?.content;

  return {
    "x-csrf-token": csrfToken,
    "Content-Type": "application/json",
  } as HeadersInit;
}
