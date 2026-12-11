import React from "react";
import { useTranslation } from "react-i18next";

import { IconCamera, IconPhone, IconSitemap } from "../icons";
import { OptionsMenuItem } from "../OptionsMenuItem";
import { Page } from "../Page";

export type CompanyPolicy = "contact-details" | "profile-picture" | "reporting-lines";

export function CompanyPoliciesPage({
  companyName,
  adminPath,
  policiesPath,
  policy,
  children,
}: {
  companyName: string;
  adminPath: string;
  policiesPath: string;
  policy?: CompanyPolicy;
  children?: React.ReactNode;
}) {
  const { t } = useTranslation();
  const indexTitle = t("Company policies");
  const policyTitles = useCompanyPolicyTitles();
  const title = policy ? policyTitles[policy] : indexTitle;
  const navigation = [{ to: adminPath, label: t("Company Administration") }];
  if (policy) navigation.push({ to: policiesPath, label: indexTitle });

  return (
    <Page title={[title, companyName]} size="small" testId="company-policies-page" navigation={navigation}>
      <div className="px-10 py-8">
        <h1 className="text-3xl font-extrabold text-content-accent">{title}</h1>
        <div className="mt-8">{children}</div>
      </div>
    </Page>
  );
}

export type CompanyPolicySummary =
  { enabled: boolean; missingCount?: number; reportUnavailable?: boolean } | "loading" | "unavailable";

const policyIcons = {
  "contact-details": IconPhone,
  "profile-picture": IconCamera,
  "reporting-lines": IconSitemap,
};

export function CompanyPoliciesIndex({
  links,
  summaries,
}: {
  links: Record<CompanyPolicy, string>;
  summaries: Record<CompanyPolicy, CompanyPolicySummary>;
}) {
  const { t, i18n } = useTranslation();
  const titles = useCompanyPolicyTitles();
  const formatCount = new Intl.NumberFormat(i18n.resolvedLanguage);

  function description(summary: CompanyPolicySummary) {
    if (summary === "loading") return t("Loading...");
    if (summary === "unavailable") return t("Could not load policy status.");
    if (!summary.enabled) return t("Disabled");

    const enabled = t("Enabled");
    if (summary.reportUnavailable) return `${enabled} · ${t("Could not load policy status.")}`;
    if (summary.missingCount === undefined) return enabled;

    return `${enabled} · ${t("Members needing an update")} (${formatCount.format(summary.missingCount)})`;
  }

  return (
    <>
      {(Object.keys(policyIcons) as CompanyPolicy[]).map((policy) => (
        <OptionsMenuItem
          key={policy}
          linkTo={links[policy]}
          icon={policyIcons[policy]}
          title={titles[policy]}
          description={description(summaries[policy])}
        />
      ))}
    </>
  );
}

export function useCompanyPolicyTitles(): Record<CompanyPolicy, string> {
  const { t } = useTranslation();
  return {
    "contact-details": t("Contact requirements"),
    "profile-picture": t("Profile picture requirement"),
    "reporting-lines": t("Reporting lines"),
  };
}
