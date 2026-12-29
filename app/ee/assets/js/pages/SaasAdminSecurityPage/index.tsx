import { useTranslation } from "react-i18next";
import { useLoadedData } from "./loader";
import * as Pages from "@/components/Pages";
import * as Paper from "@/components/PaperContainer";
import * as React from "react";

import { SecurityLimitsSection } from "./SecurityLimitsSection";
import { SecurityAlertsSection } from "./SecurityAlertsSection";

export { loader } from "./loader";

export function Page() {
  const { t } = useTranslation();
  const { securityAlerts, limits } = useLoadedData();

  return (
    <Pages.Page title={t("Security")} testId="saas-admin-security-page">
      <Paper.Root size="large">
        <Paper.Navigation items={[{ to: "/admin", label: t("Administration") }]} />
        <Paper.Body>
          <Paper.Header title={t("Security")} />
          <SecurityAlertsSection settings={securityAlerts} />
          <SecurityLimitsSection limits={limits} />
        </Paper.Body>
      </Paper.Root>
    </Pages.Page>
  );
}
