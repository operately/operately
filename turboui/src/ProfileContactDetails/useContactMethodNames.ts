import { useTranslation } from "react-i18next";

import type { ProfileContactMethodType } from "../ApiTypes";

export function useContactMethodNames(): Record<ProfileContactMethodType, string> {
  const { t } = useTranslation();

  return {
    phone: t("Phone"),
    email: t("Email"),
    slack: "Slack",
    whatsapp: "WhatsApp",
    telegram: "Telegram",
    signal: "Signal",
    discord: "Discord",
    microsoft_teams: "Microsoft Teams",
    github: "GitHub",
    linkedin: "LinkedIn",
    x: "X",
    other: t("Other"),
  };
}
