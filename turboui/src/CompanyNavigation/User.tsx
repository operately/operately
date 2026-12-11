import React from "react";
import { useTranslation } from "react-i18next";

import { Avatar } from "../Avatar";
import { BrowserDesktopLinkItems, type BrowserDesktopLinksProps } from "../BrowserDesktopLinks";
import {
  IconBell,
  IconCheck,
  IconPlus,
  IconCode,
  IconDoorExit,
  IconLockPassword,
  IconRobotFace,
  IconSettings,
  IconUserCircle,
} from "../icons";
import { Menu, MenuActionItem, MenuLinkItem, MenuSeparator } from "../Menu";
import { CompanyNavigationLinks, CompanyNavigationPerson, CompanyNavigationProps } from "./types";

export function User({
  desktopAccounts,
  browserDesktopLinks,
  me,
  links,
  onLogOut,
}: {
  desktopAccounts?: CompanyNavigationProps["desktopAccounts"];
  browserDesktopLinks?: BrowserDesktopLinksProps;
  me: CompanyNavigationPerson;
  links: CompanyNavigationLinks;
  onLogOut: () => void;
}) {
  const { t } = useTranslation();

  const multipleAccounts = desktopAccounts && desktopAccounts.accounts.length > 1;

  return (
    <Menu
      customTrigger={
        <button
          type="button"
          aria-label={t("Account")}
          className="flex items-center cursor-pointer border border-stroke-base rounded-full p-0 bg-transparent"
          style={{ height: "32px", width: "32px" }}
        >
          <Avatar person={me} size={30} />
        </button>
      }
      testId="account-menu"
      size={desktopAccounts ? "medium" : undefined}
      showArrow
      headerContent={
        multipleAccounts ? (
          t("Accounts on this device")
        ) : (
          <div className="flex flex-col -mt-1.5">
            <div className="text-sm font-medium text-content-base">{me.fullName}</div>
            <div className="text-xs text-content-dimmed">{me.email}</div>
          </div>
        )
      }
    >
      {multipleAccounts &&
        desktopAccounts.accounts.map((account) => (
          <MenuActionItem
            key={account.id}
            onClick={() => desktopAccounts.onSwitch(account.id)}
            disabled={account.id === desktopAccounts.currentAccountId}
            className={account.id === desktopAccounts.currentAccountId ? "bg-surface-highlight" : undefined}
            testId={`desktop-account-${account.id}`}
          >
            <div className="flex items-center gap-2">
              <Avatar person={account.id === desktopAccounts.currentAccountId ? me : account} size={30} />
              <div className="min-w-0 flex-1">
                <div className="truncate font-medium">{account.fullName}</div>
                <div className="truncate text-xs text-content-dimmed">{account.email}</div>
              </div>
              {account.id === desktopAccounts.currentAccountId && (
                <IconCheck size={16} aria-label={t("Current account")} />
              )}
            </div>
          </MenuActionItem>
        ))}
      {desktopAccounts && (
        <MenuActionItem icon={IconPlus} onClick={desktopAccounts.onAdd} testId="desktop-add-account">
          {t("Add another account")}
        </MenuActionItem>
      )}
      {desktopAccounts && <MenuSeparator />}
      {browserDesktopLinks && <BrowserDesktopLinkItems {...browserDesktopLinks} />}
      <MenuLinkItem icon={IconUserCircle} to={links.profileEdit} testId="profile-link">
        {t("Profile")}
      </MenuLinkItem>
      <MenuLinkItem icon={IconSettings} to={links.accountSettings} testId="settings-link">
        {t("Settings")}
      </MenuLinkItem>
      <MenuLinkItem icon={IconBell} to={links.accountNotifications} testId="notifications-link">
        {t("Notifications")}
      </MenuLinkItem>
      <MenuLinkItem icon={IconLockPassword} to={links.accountSecurity} testId="password-link">
        {t("Password & Security")}
      </MenuLinkItem>
      <MenuLinkItem icon={IconCode} to={links.accountApiTokens} testId="api-tokens-link">
        {t("API Tokens")}
      </MenuLinkItem>
      <MenuLinkItem icon={IconRobotFace} to={links.accountMcpConnections} testId="mcp-connections-link">
        {t("MCP Connections")}
      </MenuLinkItem>
      <MenuActionItem icon={IconDoorExit} onClick={onLogOut} testId="log-out-button">
        {multipleAccounts ? t("Sign out of this account") : t("Sign Out")}
      </MenuActionItem>
    </Menu>
  );
}
