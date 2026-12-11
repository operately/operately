import React from "react";
import { useTranslation } from "react-i18next";

import { IconCheck, IconExternalLink } from "../icons";
import { Menu, MenuActionItem, MenuSeparator } from "../Menu";

export interface BrowserDesktopLinksProps {
  alwaysOpen: boolean;
  onOpen: () => void;
  onTogglePreference: () => void;
}

export function useBrowserDesktopLinkLabels(alwaysOpen: boolean) {
  const { t } = useTranslation();
  return {
    open: t("Open in desktop app"),
    preference: alwaysOpen ? t("Keep links in browser") : t("Always open links in desktop app"),
  };
}

export function BrowserDesktopLinkItems({ alwaysOpen, onOpen, onTogglePreference }: BrowserDesktopLinksProps) {
  const labels = useBrowserDesktopLinkLabels(alwaysOpen);

  return (
    <>
      <MenuActionItem icon={IconExternalLink} onClick={onOpen} testId="open-in-desktop">
        {labels.open}
      </MenuActionItem>
      <MenuActionItem
        icon={alwaysOpen ? IconCheck : undefined}
        onClick={onTogglePreference}
        testId="desktop-link-preference"
      >
        {labels.preference}
      </MenuActionItem>
      <MenuSeparator />
    </>
  );
}

export function BrowserDesktopLinkMenu(props: BrowserDesktopLinksProps) {
  const { t } = useTranslation();
  return (
    <Menu triggerIcon={IconExternalLink} ariaLabel={t("Open in desktop app")} align="end">
      <BrowserDesktopLinkItems {...props} />
    </Menu>
  );
}
