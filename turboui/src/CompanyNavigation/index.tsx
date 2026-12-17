import * as React from "react";
import { autoUpdate } from "@floating-ui/dom";
import { useTranslation } from "react-i18next";

import { useBrowserDesktopLinkLabels } from "../BrowserDesktopLinks";
import { UnstyledButton } from "../Button/UnstalyedButton";
import { GlobalSearch } from "../GlobalSearch";
import {
  IconBell,
  IconBriefcase,
  IconBuildingEstate,
  IconCheck,
  IconCircleKey,
  IconCoffee,
  IconDoorExit,
  IconExternalLink,
  IconHome2,
  IconMenu2,
  IconPlus,
  IconSettings,
  IconShieldLock,
  IconSitemap,
  IconSwitch,
  IconUser,
  IconUserCircle,
} from "../icons";
import { DivLink } from "../Link";
import { OperatelyLogo } from "../Logo";
import { useWindowSizeBreakpoints } from "../utils/useWindowSizeBreakpoint";
import { Bell } from "./Bell";
import { CompanyDropdown } from "./CompanyDropdown";
import { HelpDropdown } from "./HelpDropdown";
import { NewDropdown } from "./NewDropdown";
import { CountBadge } from "./CountBadge";
import {
  CompanyNavigationLinks,
  CompanyNavigationPerson,
  CompanyNavigationProps,
  CompanyNavigationUpdate,
} from "./types";
import { truncateCompanyName } from "./truncateCompanyName";
import { UpdateBadge } from "./UpdateBadge";
import { User } from "./User";

export namespace CompanyNavigation {
  export type Person = CompanyNavigationPerson;
  export type Links = CompanyNavigationLinks;
  export type Props = CompanyNavigationProps;
  export type Update = CompanyNavigationUpdate;
}

export function CompanyNavigation(props: CompanyNavigation.Props) {
  const size = useWindowSizeBreakpoints();

  if (size === "xs") {
    return <MobileNavigation {...props} />;
  }

  return <DesktopNavigation {...props} />;
}

function MobileNavigation({
  desktopAccounts,
  browserDesktopLinks,
  companyName,
  companyCount,
  isSiteAdmin,
  links,
  onLogOut,
  workMapV2Enabled,
}: CompanyNavigation.Props) {
  const { t } = useTranslation();
  const [open, setOpen] = React.useState(false);
  const desktopLinkLabels = useBrowserDesktopLinkLabels(browserDesktopLinks?.alwaysOpen ?? false);
  const headerRef = React.useRef<HTMLDivElement>(null);
  const panelRef = React.useRef<HTMLDivElement>(null);
  const displayName = truncateCompanyName(companyName);

  React.useLayoutEffect(() => {
    const header = headerRef.current;
    const panel = panelRef.current;
    if (!open || !header || !panel) return;

    return autoUpdate(header, panel, () => {
      panel.style.height = `max(0px, calc(100dvh - ${panel.getBoundingClientRect().top}px))`;
    });
  }, [open]);

  return (
    <div ref={headerRef} className="relative transition-all z-50 py-2 bg-base border-b border-surface-outline">
      <div className="flex items-center justify-between gap-3 px-4">
        <div className="flex items-center gap-3 min-w-0">
          <DivLink className="flex items-center gap-2 cursor-pointer shrink-0" to={links.home}>
            <OperatelyLogo />
          </DivLink>
          <DivLink
            className="font-bold cursor-pointer truncate"
            to={links.home}
            title={displayName === companyName ? undefined : companyName}
          >
            {displayName}
          </DivLink>
        </div>

        <UnstyledButton
          className="shrink-0 p-2 -m-2 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-brand-1"
          ariaLabel={t("Navigation menu")}
          aria-expanded={open}
          onClick={() => setOpen((isOpen) => !isOpen)}
        >
          <IconMenu2 size={24} />
        </UnstyledButton>
      </div>

      {open && (
        <div
          ref={panelRef}
          className="flex flex-col bg-base absolute inset-x-0 top-full overflow-y-auto bg-surface-bg border-t border-surface-outline"
          onClick={() => setOpen(false)}
        >
          <MobileSectionLink to={links.home} icon={IconHome2}>
            {t("Home")}
          </MobileSectionLink>

          <MobileSectionLink to={links.workMap} icon={workMapV2Enabled ? IconSitemap : IconBuildingEstate}>
            {workMapV2Enabled ? t("Work Map") : t("Company", { context: "navigation" })}
          </MobileSectionLink>

          <MobileSectionLink to={links.profile} icon={IconBriefcase}>
            {t("My work")}
          </MobileSectionLink>

          <MobileSectionLink to={links.review} icon={IconCoffee}>
            {t("Review")}
          </MobileSectionLink>

          <MobileSectionLink to={links.people} icon={IconUserCircle}>
            {t("People", { context: "navigation" })}
          </MobileSectionLink>

          <MobileSectionLink to={links.notifications} icon={IconBell}>
            {t("Notifications")}
          </MobileSectionLink>

          <MobileSectionLink to={links.account} icon={IconUser}>
            {t("Account")}
          </MobileSectionLink>

          <MobileSectionLink to={links.companyAdmin} icon={IconCircleKey}>
            {t("Company Admin")}
          </MobileSectionLink>

          <MobileSectionLink
            to={companyCount === 1 ? links.newCompany : links.lobby}
            icon={companyCount === 1 ? IconPlus : IconSwitch}
          >
            {companyCount === 1 ? t("Create Company") : t("Switch Company")}
          </MobileSectionLink>

          {isSiteAdmin && (
            <MobileSectionLink to={links.adminPanel} icon={IconShieldLock}>
              {t("Saas Admin Panel")}
            </MobileSectionLink>
          )}

          {desktopAccounts && (
            <MobileSectionAction onClick={desktopAccounts.onOpenChooser} icon={IconSwitch}>
              {t("Switch account")}
            </MobileSectionAction>
          )}

          {browserDesktopLinks && (
            <>
              <MobileSectionAction
                testId="open-in-desktop"
                onClick={browserDesktopLinks.onOpen}
                icon={IconExternalLink}
              >
                {desktopLinkLabels.open}
              </MobileSectionAction>
              <MobileSectionAction
                testId="desktop-link-preference"
                onClick={browserDesktopLinks.onTogglePreference}
                icon={browserDesktopLinks.alwaysOpen ? IconCheck : IconSettings}
              >
                {desktopLinkLabels.preference}
              </MobileSectionAction>
            </>
          )}

          <MobileSectionAction onClick={onLogOut} icon={IconDoorExit} testId="log-out-button">
            {t("Log Out")}
          </MobileSectionAction>
        </div>
      )}
    </div>
  );
}

function MobileSectionLink({ to, children, icon }: { to: string; children: React.ReactNode; icon: React.ElementType }) {
  return (
    <DivLink
      to={to}
      className="font-semibold flex items-center gap-1 cursor-pointer group hover:bg-surface-base px-4 py-2.5 border-b border-surface-outline first:border-t"
    >
      {React.createElement(icon, { size: 16 })}
      {children}
    </DivLink>
  );
}

function MobileSectionAction({
  onClick,
  children,
  icon: Icon,
  testId,
}: {
  onClick: () => void;
  children: React.ReactNode;
  icon: React.ElementType;
  testId?: string;
}) {
  return (
    <UnstyledButton
      onClick={onClick}
      testId={testId}
      className="font-semibold flex items-center gap-1 text-left cursor-pointer hover:bg-surface-base px-4 py-2.5 border-b border-surface-outline first:border-t"
    >
      <Icon size={16} />
      {children}
    </UnstyledButton>
  );
}

function DesktopNavigation(props: CompanyNavigationProps) {
  const { t } = useTranslation();
  const { companyName, links, canAddGoal, canAddProject, canAddSpace, canInvitePeople, workMapV2Enabled } = props;

  return (
    <div className="transition-all z-50 py-1.5 bg-base border-b border-surface-outline">
      <div className="flex items-center justify-between px-4">
        <div className="flex items-center">
          <DivLink className="flex items-center gap-2 cursor-pointer" to={links.home}>
            <OperatelyLogo />
          </DivLink>

          {props.showCurrentVersion && <UpdateBadge update={props.availableUpdate} />}

          <div className="border-l border-surface-outline px-2.5 ml-4">
            <CompanyDropdown
              companyName={companyName}
              companyCount={props.companyCount}
              links={links}
              canViewCompanyDirectory={props.canViewCompanyDirectory}
              isSiteAdmin={props.isSiteAdmin}
            />
          </div>

          <div className="flex items-center gap-1 lg:gap-2.5 border-l border-surface-outline px-4">
            <SectionLink active={props.activeSection === "home"} to={links.home} icon={<IconHome2 size={16} />}>
              {t("Home")}
            </SectionLink>

            <SectionLink
              active={props.activeSection === "workMap"}
              to={links.workMap}
              icon={workMapV2Enabled ? <IconSitemap size={16} /> : <IconBuildingEstate size={16} />}
              testId="company-work-map-link"
            >
              {workMapV2Enabled ? t("Work Map") : t("Company", { context: "navigation" })}
            </SectionLink>

            <SectionLink
              active={props.activeSection === "profile"}
              to={links.profile}
              icon={<IconBriefcase size={16} />}
            >
              {t("My work")}
            </SectionLink>
          </div>

          <div className="border-l border-surface-outline pl-4">
            <SectionLink
              active={props.activeSection === "review"}
              to={links.review}
              testId="review-link"
              icon={<IconCoffee size={20} className="mb-[3px]" />}
            >
              {t("Review")}
              <CountBadge count={props.reviewCount} rightOffset={3} testId="review-link-count" />
            </SectionLink>
          </div>
        </div>

        <div className="flex items-center gap-2">
          <Search {...props} />
          <NewDropdown
            links={links}
            canAddGoal={canAddGoal}
            canAddProject={canAddProject}
            canAddSpace={canAddSpace}
            canInvitePeople={canInvitePeople}
          />
          <HelpDropdown
            contactUsHref={props.contactUsHref}
            discordUrl={props.discordUrl}
            onOpenKeyboardShortcuts={props.onOpenKeyboardShortcuts}
          />
          <Bell path={links.notifications} unreadCount={props.unreadNotificationCount} />
          <User
            desktopAccounts={props.desktopAccounts}
            browserDesktopLinks={props.browserDesktopLinks}
            me={props.me}
            links={links}
            onLogOut={props.onLogOut}
          />
        </div>
      </div>
    </div>
  );
}

interface SectionLinkProps {
  active: boolean;
  to: string;
  icon: React.ReactNode;
  children: React.ReactNode;
  testId?: string;
}

function SectionLink({ active, to, children, icon, testId }: SectionLinkProps) {
  return (
    <DivLink
      to={to}
      aria-current={active ? "page" : undefined}
      className="relative flex items-center gap-1 text-sm font-medium cursor-pointer group hover:bg-surface-base px-1.5 py-0.5 rounded whitespace-nowrap"
      testId={testId}
    >
      {icon}
      {children}
      {active && <span aria-hidden className="absolute inset-x-1 -bottom-2.5 h-0.5 bg-link-base" />}
    </DivLink>
  );
}

function Search(props: CompanyNavigationProps) {
  return (
    <div className="hidden lg:block">
      <GlobalSearch
        search={props.search}
        onNavigate={props.onNavigate}
        fullTextSearchPath={props.fullTextSearchPath}
        testId="header-global-search"
      />
    </div>
  );
}
