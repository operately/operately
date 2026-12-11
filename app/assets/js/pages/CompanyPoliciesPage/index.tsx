import React from "react";
import { Navigate, useParams } from "react-router";
import { CompanyPoliciesPage } from "turboui";

import { emptyLoader } from "@/components/Pages";
import { usePaths } from "@/routes/paths";
import type { PageModule } from "@/routes/types";
import { useCompanyLoaderData } from "@/routes/useCompanyLoaderData";
import { CompanyContactPolicy } from "./CompanyContactPolicy";
import { CompanyPolicyIndex } from "./CompanyPolicyIndex";
import { CompanyProfilePolicy } from "./CompanyProfilePolicy";

function Page() {
  const { policy } = useParams();
  const { company } = useCompanyLoaderData();
  const paths = usePaths();
  const adminPath = paths.companyAdminPath();
  const policiesPath = paths.companyPoliciesPath();

  if (!company.permissions?.canEditDetails) return <Navigate to={adminPath} replace />;

  if (
    policy !== undefined &&
    policy !== "contact-details" &&
    policy !== "profile-picture" &&
    policy !== "reporting-lines"
  ) {
    return <Navigate to={policiesPath} replace />;
  }

  return (
    <CompanyPoliciesPage companyName={company.name} adminPath={adminPath} policiesPath={policiesPath} policy={policy}>
      {policy === undefined && <CompanyPolicyIndex />}
      {policy === "contact-details" && <CompanyContactPolicy />}
      {policy === "profile-picture" && <CompanyProfilePolicy key={policy} requirement="profile_picture" />}
      {policy === "reporting-lines" && <CompanyProfilePolicy key={policy} requirement="manager" />}
    </CompanyPoliciesPage>
  );
}

export default { name: "CompanyPoliciesPage", loader: emptyLoader, Page } satisfies PageModule;
