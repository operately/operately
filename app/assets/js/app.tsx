import { setupTestErrorLogger } from "@/utils/errorLogger";
setupTestErrorLogger();

import React from "react";
import { createRoot } from "react-dom/client";

import * as Signals from "@/signals";
import * as Sentry from "@sentry/react";
import axios from "axios";
import {
  createBrowserRouter,
  createRoutesFromChildren,
  matchRoutes,
  RouterProvider,
  useLocation,
  useNavigationType,
} from "react-router";

import { PagePreloading } from "./routes/preloading/PagePreloading";
import { createAppRoutes } from "./routes";
import { reportError } from "./routes/reportError";
import { ThemeProvider } from "@/contexts/ThemeContext";

import Api from "@/api";
import { startAnalytics } from "@/analytics";
import AdminApi from "@/ee/admin_api";
import { ADMIN_API_BASE_PATH } from "@/ee/admin_api/queryClient";
import "./i18n";

import "@/api/socket";
import { useTranslation } from "react-i18next";
import { showSuccessToast, ToasterBar } from "turboui";
import { filterExpectedRequestErrors, installSentryAxiosInterceptor } from "@/utils/axiosErrorReporting";
import { configureSentryUser } from "@/utils/sentryContext";
import { QueryClientProvider } from "@tanstack/react-query";
import { queryClient } from "@/api/queryClient";
import { recordDynamicImportError } from "@/api/staleClient";
import { registerApplicationTeardown, teardownApplication } from "@/applicationTeardown";
import { openDesktopOnEntry } from "@/features/desktopLinks";
import { DesktopLinkLandingPage, trackDesktopLinkLandingPage } from "@/features/desktopLinks/landingPage";

// Development can reload the entry module while its previous root is still mounted.
if (window.appConfig.environment === "dev") teardownApplication();

Api.default.setBasePath("/api/v2");
AdminApi.default.setBasePath(ADMIN_API_BASE_PATH);

Signals.init();

if (window.appConfig.sentry.enabled) {
  Sentry.init({
    dsn: window.appConfig.sentry.dsn,
    release: window.appConfig.version,
    environment: window.appConfig.environment,
    integrations: [
      Sentry.reactRouterV7BrowserTracingIntegration({
        useEffect: React.useEffect,
        useLocation,
        useNavigationType,
        createRoutesFromChildren,
        matchRoutes,
      }),
    ],
    tracesSampleRate: 0,
    beforeSend: filterExpectedRequestErrors,
  });

  configureSentryUser();
  installSentryAxiosInterceptor(axios);
}

window.addEventListener("vite:preloadError", recordDynamicImportError);

const createRouter = window.appConfig.sentry.enabled
  ? Sentry.wrapCreateBrowserRouterV7(createBrowserRouter)
  : createBrowserRouter;
openDesktopOnEntry();
const routes = createAppRoutes(createRouter);
const getDesktopLinkLandingKey = window.appConfig.desktopLinksEnabled ? trackDesktopLinkLandingPage(routes) : undefined;
startAnalytics(routes);

const rootElement: HTMLElement | null = document.getElementById("root");

function DesktopSwitchConfirmation() {
  const { t } = useTranslation();
  React.useEffect(() => {
    const email = window.appConfig.switchedAccountEmail;
    if (email) showSuccessToast(t("Switched to {{email}}", { email }), "", { id: "desktop-account-switched" });
  }, [t]);
  return null;
}

const App: JSX.Element = (
  <React.StrictMode>
    <QueryClientProvider client={queryClient}>
      <ToasterBar />
      {window.appConfig.switchedAccountEmail && <DesktopSwitchConfirmation />}
      <ThemeProvider>
        <PagePreloading router={routes}>
          <DesktopLinkLandingPage.Provider value={getDesktopLinkLandingKey}>
            <RouterProvider router={routes} onError={reportError} />
          </DesktopLinkLandingPage.Provider>
        </PagePreloading>
      </ThemeProvider>
    </QueryClientProvider>
  </React.StrictMode>
);

if (rootElement !== null) {
  const root = createRoot(rootElement);
  registerApplicationTeardown(() => {
    window.removeEventListener("vite:preloadError", recordDynamicImportError);
    root.unmount();
    routes.dispose();
  });
  root.render(App);
} else {
  console.error("Root element not found");
}
