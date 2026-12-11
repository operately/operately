import { useTranslation } from "react-i18next";
import * as React from "react";

import { Outlet } from "react-router";

import { BrowserDesktopLinkPrompt } from "@/features/desktopLinks/BrowserDesktopLinkPrompt";
import { DevBar } from "@/features/DevBar";
import { useScrollToTopOnNavigationChange } from "@/hooks/useScrollToTopOnNavigationChange";
import { DivLink } from "turboui";
import { OperatelyLogo } from "@/components/OperatelyLogo";
import { SecondaryButton, IconDoorExit } from "turboui";

export default function SaasAdminLayout() {
  const outletDiv = React.useRef<HTMLDivElement>(null);

  useScrollToTopOnNavigationChange({ outletDiv });

  return (
    <div className="flex flex-col h-screen">
      <BrowserDesktopLinkPrompt />
      <Navigation />
      <div className="flex-1 overflow-y-auto" ref={outletDiv}>
        <Outlet />
      </div>
      <DevBar />
    </div>
  );
}

function Navigation() {
  const { t } = useTranslation();
  return (
    <div className="mt-8 max-w-6xl mx-auto w-full px-8">
      <div className="flex items-center justify-between">
        <DivLink className="flex items-center gap-2 cursor-pointer" to={"/admin"}>
          <OperatelyLogo width="32px" height="32px" />
          <div className="">
            <span className="font-bold leading-snug">{t("Operately")}</span>
            <div className="text-xs text-content-accent leading-snug">{t("Saas Admin Panel")}</div>
          </div>
        </DivLink>

        <div>
          <SecondaryButton linkTo="/" size="sm">
            <IconDoorExit className="inline-block mr-2" size={16} /> {t("Exit Admin Panel")}
          </SecondaryButton>
        </div>
      </div>
    </div>
  );
}
