import { reportQueryError } from "@/api/queryErrors";
import React from "react";

import { setDevData } from "@/features/DevBar/useDevBarData";
import { isSsoOnly, oidcAuthUrl } from "@/utils/sso";
import { isUnauthorizedError, loginPath } from "@/utils/unauthorized";
import nprogress from "nprogress";
import { redirect, redirectDocument } from "react-router";
import { PageModule } from "./types";

interface Options {
  auth?: boolean;
  preload?: boolean;
}

const defaultOptions: Options = {
  auth: true,
  preload: true,
};

export function pageRoute(path: string, pageModule: PageModule, options: Options = {}) {
  options = { ...defaultOptions, ...options };

  const Element = pageModule.Page;

  return {
    path: path,
    loader: pageLoader(path, pageModule, options),
    // Used for preloading, which doesn't need navigation effects or authentication redirects.
    handle: { dataLoader: pageModule.preload ?? pageModule.loader, auth: options.auth, preload: options.preload },
    element: <Element />,
    shouldRevalidate: pageModule.shouldRevalidate,
  };
}

function pageLoader(path: string, page: PageModule, options: Options) {
  return async (req: any) => {
    if (options.auth) {
      checkAuth();
    }

    try {
      setDevData({ networkRequests: 0 });

      const start = performance.now();
      startProgressIndicator(req);

      page.onNavigate?.(req);
      const data = await page.loader(req);

      stopProgressIndicator();
      const end = performance.now();

      setDevData({ pageName: page.name, loadTime: end - start });

      return data;
    } catch (error) {
      reportQueryError(error);
      stopProgressIndicator();
      if (isUnauthorizedError(error)) throw loginRedirect();

      if (hasHttpStatus(error, 500)) {
        console.log("Error loading page", path, error);
      }

      throw error;
    }
  };
}

function startProgressIndicator(req: any) {
  if (req.request.url === document.URL) {
    nprogress.start();
  }
}

function stopProgressIndicator() {
  if (nprogress.isStarted()) {
    nprogress.done();
  }
}

function loginRedirect() {
  if (window.appConfig.desktop) return redirectDocument("/desktop");
  if (isSsoOnly()) {
    const { pathname, search, hash } = window.location;
    const redirectTo = pathname === "/" ? null : pathname + search + hash;
    const inviteToken = new URLSearchParams(search).get("invite_token");
    return redirectDocument(oidcAuthUrl({ redirectTo, inviteToken }));
  }
  return redirect(loginPath());
}

function hasHttpStatus(error: unknown, status: number): boolean {
  return typeof error === "object" && error !== null && "status" in error && error.status === status;
}

export function checkAuth() {
  if (!window.appConfig.configured) {
    stopProgressIndicator();
    throw redirect("/setup");
  }

  if (!window.appConfig.account?.id) {
    stopProgressIndicator();
    throw loginRedirect();
  }
}
