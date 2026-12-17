import type { CompanyNavigation } from "turboui";
import type { AnalyticsConfig, AnalyticsSdk } from "./analytics/browser";

declare global {
  interface SentryConfig {
    dsn: string;
    enabled: boolean;
  }

  interface ApiConfig {
    socketToken: string;
  }

  interface AppConfig {
    configured: boolean;
    desktop: boolean;
    desktopLinksEnabled: boolean;
    desktopAccounts?: CompanyNavigation.Person[];
    switchedAccountEmail?: string | null;
    environment: string;
    baseUrl?: string;
    demoBuilder: boolean;

    allowLoginWithEmail: boolean;
    allowSignupWithEmail: boolean;

    allowLoginWithGoogle: boolean;
    allowSignupWithGoogle: boolean;

    allowLoginWithOidc: boolean;
    allowSignupWithOidc: boolean;
    oidcProviderName: string;
    ssoOnly: boolean;

    version: string;
    releaseVersion?: string | null;
    sentry: SentryConfig;
    api: ApiConfig;

    showDevBar: boolean;
    analytics?: AnalyticsConfig;
    account: {
      id: string;
    };

    discordUrl: string;
    bookDemoUrl: string;
    billingEnabled: boolean;
    updateBadgeEnabled?: boolean;
  }

  interface Window {
    appConfig: AppConfig;
    operatelyDesktop?: boolean;
    posthog?: AnalyticsSdk;
    __tests?: any;
  }
}

export {};
