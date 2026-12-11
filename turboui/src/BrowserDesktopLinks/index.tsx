import React from "react";
import { useTranslation } from "react-i18next";

import { PrimaryButton, SecondaryButton } from "../Button";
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

export function DesktopLinkPromptBanner({
  onOpenDesktop,
  onKeepBrowser,
}: {
  onOpenDesktop: () => void;
  onKeepBrowser: () => void;
}) {
  const { t } = useTranslation();
  const question = t("Open Operately links in the desktop app?");

  return (
    <section
      aria-label={question}
      data-test-id="desktop-link-prompt"
      className="shrink-0 border-b border-surface-outline bg-surface-dimmed text-content-base"
    >
      <div className="mx-auto flex max-w-7xl flex-col gap-2 px-4 py-2.5 sm:flex-row sm:items-center sm:justify-between">
        <p className="text-sm font-semibold">{question}</p>
        <div className="flex flex-wrap gap-2">
          <PrimaryButton size="xs" onClick={onOpenDesktop} testId="desktop-link-prompt-open">
            {t("Always open links in desktop app")}
          </PrimaryButton>
          <SecondaryButton size="xs" onClick={onKeepBrowser} testId="desktop-link-prompt-keep-browser">
            {t("Keep links in browser")}
          </SecondaryButton>
        </div>
      </div>
    </section>
  );
}
