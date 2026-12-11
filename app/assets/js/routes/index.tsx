import React from "react";
import Api from "@/api";
import ErrorPage from "./ErrorPage";

import pages from "@/pages";
import { legacyLoader as legacyKanbanLoader } from "@/pages/SpaceKanbanPage/legacyLoader";

import { createBrowserRouter, ShouldRevalidateFunction } from "react-router";
import { companyLoader } from "./companyLoader";
import { compareIds } from "./paths";
import { pageRoute } from "./pageRoute";
import { useLogoutTransition } from "./logoutTransition";
import { CompanyDataBoundary } from "./useCompanyLoaderData";

import { CurrentCompanyProvider } from "@/contexts/CurrentCompanyContext";
import { LanguageProvider } from "@/contexts/LanguageContext";
import { RouteLanguageProvider } from "@/contexts/RouteLanguageProvider";
import { TimezoneProvider } from "@/contexts/TimezoneContext";

import { saasAdminRoutes } from "@/ee/routes";
import CompanyLayout from "@/layouts/CompanyLayout";
import NonCompanyLayout from "@/layouts/NonCompanyLayout";
import { BrowserDesktopMenu } from "@/features/desktopLinks/BrowserDesktopMenu";
import { BrowserDesktopLinkPrompt } from "@/features/desktopLinks/BrowserDesktopLinkPrompt";

function NonCompanyRoutes() {
  return (
    <RouteLanguageProvider>
      <NonCompanyLayout />
      <BrowserDesktopMenu />
    </RouteLanguageProvider>
  );
}

function BrowserRouteErrorPage() {
  return (
    <RouteLanguageProvider>
      <div className="flex h-dvh flex-col">
        <BrowserDesktopLinkPrompt />
        <div className="relative min-h-0 flex-1 overflow-y-auto">
          <ErrorPage />
        </div>
      </div>
      <BrowserDesktopMenu />
    </RouteLanguageProvider>
  );
}

function CompanyRoutes() {
  const loggingOut = useLogoutTransition();
  if (loggingOut) return null;

  return (
    <CurrentCompanyProvider>
      <TimezoneProvider>
        <LanguageProvider>
          <CompanyDataBoundary>
            <CompanyLayout />
          </CompanyDataBoundary>
        </LanguageProvider>
      </TimezoneProvider>
    </CurrentCompanyProvider>
  );
}

export function createAppRoutes(createRouter: typeof createBrowserRouter = createBrowserRouter) {
  return createRouter([
    {
      path: "/",
      element: <NonCompanyRoutes />,
      errorElement: <BrowserRouteErrorPage />,
      children: [
        pageRoute("/public/documents/:token", pages.PublicDocumentPage, { auth: false, preload: false }),
        pageRoute("/log_in", pages.LoginPage, { auth: false }),
        pageRoute("/sign_up", pages.SignUpPage, { auth: false }),
        pageRoute("/sign_up/email", pages.SignUpWithEmailPage, { auth: false }),
        pageRoute("/forgot-password", pages.ForgotPasswordPage, { auth: false }),
        pageRoute("/reset-password", pages.ResetPasswordPage, { auth: false }),

        pageRoute("", pages.LobbyPage, { preload: false }),
        pageRoute("/company-import", pages.CompanyImportPage, { preload: false }),
        pageRoute("/billing/pick-company", pages.BillingPickCompanyPage, { preload: false }),
        pageRoute("/new", pages.NewCompanyPage),
        pageRoute("/templates/:templateId/use", pages.CuratedTemplateEntryPage, { preload: false }),
        pageRoute("/setup", pages.SetupPage, { auth: false, preload: false }),
        pageRoute("/join", pages.JoinPage, { auth: false, preload: false }),
        pageRoute("/join/:token", pages.InviteLinkJoinPage, { auth: false, preload: false }),
        pageRoute("/join/:token/full", pages.InviteLinkFullPage, { auth: false, preload: false }),
      ],
    },
    saasAdminRoutes(),
    {
      id: "companyRoot",
      path: "/:companyId",
      loader: companyLoader,
      element: <CompanyRoutes />,
      errorElement: <BrowserRouteErrorPage />,
      shouldRevalidate: companyShouldRevalidate,
      children: [
        pageRoute("", pages.HomePage),
        pageRoute("templates/:templateId/use", pages.CuratedTemplateUsePage),
        pageRoute("search", pages.SearchPage),
        pageRoute("invite-team", pages.InviteTeamPage, { preload: false }),
        pageRoute("invite-people", pages.MemberTypeSelectionPage),
        pageRoute("review", pages.ReviewPage),
        pageRoute("notifications", pages.NotificationsPage),

        pageRoute("admin", pages.CompanyAdminPage),
        pageRoute("admin/billing", pages.CompanyBillingPage, { preload: false }),
        pageRoute("admin/billing/plans", pages.CompanyBillingPlanSelectionPage, { preload: false }),
        pageRoute("admin/billing/cancel", pages.CompanyBillingCancellationPage, { preload: false }),
        pageRoute("admin/export-company", pages.CompanyExportPage),
        pageRoute("admin/manage-admins", pages.CompanyAdminManageAdminsPage),
        pageRoute("admin/manage-people", pages.CompanyAdminManagePeoplePage),
        pageRoute("admin/manage-people/add", pages.CompanyAdminAddPeoplePage),
        pageRoute("admin/manage-trusted-email-domains", pages.CompanyAdminTrustedEmailDomainsPage),
        pageRoute("admin/restore-suspended-people", pages.CompanyAdminRestoreSuspendedPeoplePage),
        pageRoute("admin/permissions", pages.CompanyPermissionsPage),
        pageRoute("admin/policies", pages.CompanyPoliciesPage),
        pageRoute("admin/policies/:policy", pages.CompanyPoliciesPage),
        pageRoute("admin/rename", pages.CompanyRenamePage),

        pageRoute("account", pages.AccountPage),
        pageRoute("account/settings", pages.AccountSettingsPage),
        pageRoute("account/settings/notifications", pages.AccountNotificationSettingsPage),
        pageRoute("account/security", pages.AccountSecurityPage),
        pageRoute("account/security/api-tokens", pages.AccountApiTokensPage),
        pageRoute("account/security/api-tokens/usage", pages.AccountApiTokensUsagePage),
        pageRoute("account/security/mcp-connections", pages.AccountMcpConnectionsPage),
        pageRoute("account/security/change-password", pages.AccountChangePasswordPage),
        pageRoute("account/security/change-email", pages.AccountChangeEmailPage),

        pageRoute("people", pages.PeoplePage),
        pageRoute("people/org-chart", pages.PeopleOrgChartPage),
        pageRoute("people/:id", pages.ProfilePage),
        pageRoute("people/:id/profile/edit", pages.ProfileEditPage),

        pageRoute("spaces/new", pages.SpaceAddPage),
        pageRoute("spaces/:id", pages.SpacePage),
        pageRoute("spaces/:id/edit", pages.SpaceEditPage),
        pageRoute("spaces/:id/tools-config", pages.SpaceToolsConfigurationPage),
        pageRoute("spaces/:id/projects/new", pages.ProjectAddPage),
        pageRoute("spaces/:id/discussions", pages.SpaceDiscussionsPage),
        pageRoute("spaces/:id/discussions/new", pages.DiscussionNewPage),
        pageRoute("spaces/:id/discussions/drafts", pages.DiscussionDraftsPage),
        pageRoute("spaces/:id/goals/new", pages.GoalAddPage),
        pageRoute("spaces/:id/access", pages.SpaceAccessManagementPage),
        pageRoute("spaces/:id/edit/general-access", pages.SpaceEditGeneralAccessPage),
        pageRoute("spaces/:id/add-members", pages.SpaceAddMembersPage),
        pageRoute("spaces/:id/work-map", pages.SpaceWorkMapPage),
        pageRoute("spaces/:id/work-map/v2", pages.WorkMapV2Page),
        pageRoute("spaces/:id/boards/:boardId", pages.SpaceKanbanPage),
        pageRoute("spaces/:id/kpis", pages.SpaceKpisPage),
        pageRoute("spaces/:id/kpis/:kpiId", pages.SpaceKpisPage),
        pageRoute("spaces/:id/project-templates", pages.ProjectTemplatesPage),

        // Redirect legacy kanban links to the space's default board, preserving query parameters such as taskId.
        pageRoute("spaces/:id/kanban", { ...pages.SpaceKanbanPage, loader: legacyKanbanLoader }, { preload: false }),

        pageRoute("resource-hubs/:id", pages.ResourceHubPage),
        pageRoute("resource-hubs/:id/drafts", pages.ResourceHubDraftsPage),
        pageRoute("resource-hubs/:id/new-document", pages.ResourceHubNewDocumentPage),
        pageRoute("resource-hubs/:id/new-link", pages.ResourceHubNewLinkPage),
        pageRoute("folders/:id", pages.ResourceHubFolderPage),
        pageRoute("documents/:id", pages.ResourceHubDocumentPage),
        pageRoute("documents/:id/edit", pages.ResourceHubEditDocumentPage),
        pageRoute("documents/:id/versions", pages.ResourceHubDocumentVersionsPage),
        pageRoute("documents/:id/versions/:versionNumber", pages.ResourceHubDocumentVersionComparisonPage),
        pageRoute("files/:id", pages.ResourceHubFilePage),
        pageRoute("files/:id/edit", pages.ResourceHubEditFilePage),
        pageRoute("links/:id", pages.ResourceHubLinkPage),
        pageRoute("links/:id/edit", pages.ResourceHubEditLinkPage),

        pageRoute("tasks/:id", pages.TaskPage),

        pageRoute("discussions/:id", pages.DiscussionPage),
        pageRoute("discussions/:id/edit", pages.DiscussionEditPage),

        pageRoute("work-map", pages.CompanyWorkMapPage),
        pageRoute("kpis", pages.CompanyKpisPage, { preload: false }),
        pageRoute("work-map/v2", pages.WorkMapV2Page),
        pageRoute("project-templates", pages.ProjectTemplatesPage),
        pageRoute("project-templates/:templateId/discussions/new", pages.ProjectTemplateDiscussionNewPage),
        pageRoute("project-templates/:templateId/discussions/:id/edit", pages.ProjectTemplateDiscussionEditPage),
        pageRoute("project-templates/:templateId/discussions/:id", pages.ProjectTemplateDiscussionPage),
        pageRoute("project-templates/:templateId/documents/new", pages.ProjectTemplateNewDocumentPage),
        pageRoute("project-templates/:templateId/documents/:id/edit", pages.ProjectTemplateEditDocumentPage),
        pageRoute("project-templates/:templateId/documents/:id", pages.ProjectTemplateDocumentPage),
        pageRoute("project-templates/:templateId/links/new", pages.ProjectTemplateNewLinkPage),
        pageRoute("project-templates/:templateId/links/:id/edit", pages.ProjectTemplateEditLinkPage),
        pageRoute("project-templates/:templateId/links/:id", pages.ProjectTemplateLinkPage),
        pageRoute("project-templates/:templateId/files/:id/edit", pages.ProjectTemplateEditFilePage),
        pageRoute("project-templates/:templateId/files/:id", pages.ProjectTemplateFilePage),
        pageRoute("project-templates/:templateId/milestones/:id", pages.ProjectTemplateMilestonePage),
        pageRoute("project-templates/:id", pages.ProjectTemplatePage),

        pageRoute("goals/new", pages.GoalAddPage),
        pageRoute("goals/:id", pages.GoalPage),
        pageRoute("goals/:id/md", pages.GoalAsMarkdownPage),
        pageRoute("goals/:goalId/access", pages.GoalAccessManagementPage),
        pageRoute("goals/:goalId/access/add", pages.GoalAccessAddPage),
        pageRoute("goals/:goalId/edit/permissions", pages.GoalEditAccessLevelsPage),
        pageRoute("goals/:goalId/complete", pages.GoalClosingPage),
        pageRoute("goals/:goalId/reopen", pages.GoalReopenPage),
        pageRoute("goals/:goalId/progress-updates/new", pages.GoalCheckInNewPage),
        pageRoute("goals/:goalId/check-ins/new", pages.GoalCheckInNewPage),
        pageRoute("goals/:goalId/discussions/new", pages.GoalDiscussionNewPage),

        pageRoute("goal-check-ins/:id", pages.GoalCheckInPage),
        pageRoute("goal-updates/:id", pages.GoalCheckInPage),

        pageRoute("goal-activities/:id", pages.GoalActivityPage),
        pageRoute("goal-discussions/:id", pages.GoalDiscussionPage),
        pageRoute("goal-discussions/:id/edit", pages.GoalDiscussionEditPage),

        pageRoute("projects/new", pages.ProjectAddPage),
        pageRoute("projects/:projectID/pause", pages.ProjectPausePage),
        pageRoute("projects/:projectID/resume", pages.ProjectResumePage),
        pageRoute("projects/:projectID/close", pages.ProjectClosePage),
        pageRoute("projects/:projectID/retrospective", pages.ProjectRetrospectivePage),
        pageRoute("projects/:projectID/retrospective/edit", pages.ProjectRetrospectiveEditPage),
        pageRoute("projects/:projectID/check-ins/new", pages.ProjectCheckInNewPage),
        pageRoute("projects/:projectID/discussions/new", pages.ProjectDiscussionNewPage),
        pageRoute("projects/:id", pages.ProjectPage),
        pageRoute("projects/:id/md", pages.ProjectAsMarkdownPage),

        pageRoute("project-check-ins/:id", pages.ProjectCheckInPage),
        pageRoute("project-check-ins/:id/edit", pages.ProjectCheckInEditPage),
        pageRoute("project-discussions/:id", pages.ProjectDiscussionPage),
        pageRoute("project-discussions/:id/edit", pages.ProjectDiscussionEditPage),

        pageRoute("project-activities/:id", pages.ProjectActivityPage),

        pageRoute("milestones/:id", pages.MilestonePage),

        pageRoute("*", pages.NotFoundPage),
      ],
    },
  ]);
}

const companyShouldRevalidate: ShouldRevalidateFunction = ({
  currentUrl,
  nextUrl,
  nextParams,
  defaultShouldRevalidate,
}) => {
  // An interrupted navigation may have already changed or cleared the company header.
  if (!compareIds(Api.default.getHeaders()["x-company-id"], nextParams.companyId)) return true;

  if (currentUrl.pathname === nextUrl.pathname && currentUrl.search !== nextUrl.search) {
    return false;
  }

  return defaultShouldRevalidate;
};
