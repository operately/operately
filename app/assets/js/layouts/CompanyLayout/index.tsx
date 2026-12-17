import { workMapV2Enabled } from "@/hooks/useWorkMapV2Enabled";
import { MemberOnboarding } from "./MemberOnboarding";
import { contactUsLink } from "./contactUsLink";
import * as React from "react";

import { CompanyNavigation } from "turboui";

import csrfToken from "@/utils/csrf_token";
import { logOutAndRedirect } from "@/routes/auth";
import { Outlet, useLocation, useNavigate } from "react-router";

import { KeyboardShortcutsModal, useKeyboardShortcutsModal } from "./KeyboardShortcutsModal";

import { useMe } from "@/contexts/CurrentCompanyContext";
import { useBrowserDesktopLinks } from "@/features/desktopLinks";
import { BrowserDesktopLinkPrompt } from "@/features/desktopLinks/BrowserDesktopLinkPrompt";
import { DevBar } from "@/features/DevBar";
import { useScrollToTopOnNavigationChange } from "@/hooks/useScrollToTopOnNavigationChange";
import * as Billing from "@/models/billing";
import * as Companies from "@/models/companies";
import { useAssignmentsCount, useReviewRefreshSignal } from "@/models/assignments";
import * as Notifications from "@/models/notifications";
import * as People from "@/models/people";
import { Paths, usePaths } from "@/routes/paths";
import { companySearchPathBuilder, useGlobalSearchHandler } from "./useGlobalSearch";
import { useProductRelease } from "@/models/productReleases/useProductRelease";
import { useCompanyLoaderData, useRefreshCompanyLoader } from "@/routes/useCompanyLoaderData";
import { toAvailableUpdate } from "@/utils/versions";
import { BillingDangerBanner } from "./BillingDangerBanner";
import { ContactPolicyBanner } from "./ContactPolicyBanner";
import { ProductReleaseAnnouncementBanner } from "./ProductReleaseAnnouncementBanner";
import { SiteMessageBanner } from "./SiteMessageBanner";
import { SupportSessionBanner } from "./SupportSessionBanner";

export default function CompanyLayout() {
  const outletDiv = React.useRef<HTMLDivElement>(null);
  const keyboardShortcutsModal = useKeyboardShortcutsModal();
  const refresh = useRefreshCompanyLoader();
  const { productRelease, canAnnounce } = useProductRelease();

  useScrollToTopOnNavigationChange({ outletDiv });
  Billing.useBillingUpdatedSignal(refresh);

  return (
    <div className="flex flex-col h-screen">
      <BrowserDesktopLinkPrompt />
      <SiteMessageBanner />
      <ProductReleaseAnnouncementBanner productRelease={productRelease} canAnnounce={canAnnounce} />
      <Navigation onOpenKeyboardShortcuts={keyboardShortcutsModal.open} productRelease={productRelease} />
      <SupportSessionBanner />

      <BillingDangerBanner />
      <ContactPolicyBanner />

      <div className="relative flex-1 min-h-0 overflow-y-auto [anchor-name:--company-page]" ref={outletDiv}>
        <Outlet />
      </div>

      <MemberOnboarding />
      <DevBar />
      <KeyboardShortcutsModal isOpen={keyboardShortcutsModal.isOpen} onClose={keyboardShortcutsModal.close} />
    </div>
  );
}

function Navigation({
  onOpenKeyboardShortcuts,
  productRelease,
}: {
  onOpenKeyboardShortcuts: () => void;
  productRelease: ReturnType<typeof useProductRelease>["productRelease"];
}) {
  const { company, canAddGoal, canAddProject } = useCompanyLoaderData();
  const { data: companiesData } = Companies.useCompanies();
  const { data: accountData } = People.useGetAccount();
  const me = useMe()!;
  const paths = usePaths();
  const navigate = useNavigate();
  const { pathname } = useLocation();
  const unreadNotificationCount = Notifications.useUnreadCount();
  const [reviewCount, refetchReviewCount] = useAssignmentsCount();
  useReviewRefreshSignal(refetchReviewCount);
  const search = useGlobalSearchHandler();
  const fullTextSearchPath = companySearchPathBuilder(paths);

  const switchAccountInput = React.useRef<HTMLInputElement>(null);
  const desktopAccounts = window.appConfig.desktopAccounts;
  const browserDesktopLinks = useBrowserDesktopLinks();
  function activeSection(): CompanyNavigation.Props["activeSection"] {
    if (/\/work-map(?:\/v2)?\/?$/.test(pathname)) return "workMap";
    if (pathname === paths.homePath()) return "home";
    if (pathname === paths.profilePath(me.id)) return "profile";
    if (pathname === paths.reviewPath()) return "review";
    return undefined;
  }

  const props: CompanyNavigation.Props = {
    activeSection: activeSection(),
    browserDesktopLinks,
    desktopAccounts: desktopAccounts && {
      accounts: desktopAccounts,
      currentAccountId: window.appConfig.account.id,
      onAdd: () => window.location.assign("/desktop/add"),
      onOpenChooser: () => window.location.assign("/desktop/accounts"),
      onSwitch: (id) => {
        const input = switchAccountInput.current;
        if (input) {
          input.value = id;
          input.form?.requestSubmit();
        }
      },
    },
    companyName: company.name,
    companyCount: companiesData?.companies.length,
    workMapV2Enabled: workMapV2Enabled(company),
    isSiteAdmin: accountData?.account.siteAdmin ?? false,
    me: {
      id: me.id,
      fullName: me.fullName,
      email: me.email,
      avatarUrl: me.avatarUrl,
    },
    links: {
      home: paths.homePath(),
      workMap: paths.workMapPath(),
      profile: paths.profilePath(me.id),
      review: paths.reviewPath(),
      people: paths.peoplePath(),
      notifications: paths.notificationsPath(),
      account: paths.accountPath(),
      companyAdmin: paths.companyAdminPath(),
      adminPanel: "/admin",
      lobby: Paths.lobbyPath(),
      newCompany: Paths.newCompanyPath(),
      newGoal: paths.newGoalPath(),
      newProject: paths.newProjectPath(),
      newSpace: paths.newSpacePath(),
      invitePeople: paths.invitePeoplePath(),
      profileEdit: paths.profileEditPath(me.id),
      accountSettings: paths.accountSettingsPath(),
      accountNotifications: paths.accountNotificationSettingsPath(),
      accountSecurity: paths.accountSecurityPath(),
      accountApiTokens: paths.accountApiTokensPath(),
      accountMcpConnections: paths.accountMcpConnectionsPath(),
    },
    canViewCompanyDirectory: company.permissions?.canView || false,
    canAddGoal,
    canAddProject,
    canAddSpace: company.permissions?.canCreateSpace || false,
    canInvitePeople: company.permissions?.canInviteMembers || false,
    unreadNotificationCount,
    reviewCount,
    discordUrl: window.appConfig.discordUrl,
    contactUsHref: contactUsLink(company.name, company.id),
    onOpenKeyboardShortcuts,
    onLogOut: logOutAndRedirect,
    search,
    onNavigate: navigate,
    fullTextSearchPath,
    showCurrentVersion: window.appConfig.updateBadgeEnabled !== false,
    availableUpdate: toAvailableUpdate(productRelease, window.appConfig.releaseVersion),
  };

  return (
    <>
      <CompanyNavigation {...props} />
      {desktopAccounts && (
        <form hidden method="post" action="/desktop/switch">
          <input type="hidden" name="_csrf_token" value={csrfToken() ?? ""} />
          <input ref={switchAccountInput} type="hidden" name="account_id" />
        </form>
      )}
    </>
  );
}
