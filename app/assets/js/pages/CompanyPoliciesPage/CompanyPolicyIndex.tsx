import React from "react";
import { CompanyPoliciesIndex, type CompanyPolicySummary } from "turboui";

import type { ProfilePolicyRequirement } from "@/api";
import { useContactPolicy, useContactPolicyStatuses } from "@/models/companies/contactPolicy";
import { useProfilePolicySettings } from "@/models/companies/profilePolicy";
import { usePaths } from "@/routes/paths";

export function CompanyPolicyIndex() {
  const paths = usePaths();
  const contact = useContactPolicy();
  const contactEnabled = Boolean(contact.data?.requiredTypes.length);
  const contactReport = useContactPolicyStatuses(contactEnabled);
  const profile = useProfilePolicySettings();

  function profileSummary(requirement: ProfilePolicyRequirement): CompanyPolicySummary {
    if (!profile.data) return profile.isError ? "unavailable" : "loading";
    const enabled = requirement === "manager" ? profile.data.requireManager : profile.data.requireProfilePicture;
    const missingCount = profile.data.members.filter((member) =>
      member.missingRequirements.includes(requirement),
    ).length;
    return { enabled, missingCount };
  }

  const contactSummary: CompanyPolicySummary = contact.data
    ? {
        enabled: contactEnabled,
        missingCount: contactReport.data?.members.filter((member) => member.missingTypes.length > 0).length,
        reportUnavailable: contactReport.isError && !contactReport.data,
      }
    : contact.isError
      ? "unavailable"
      : "loading";

  return (
    <CompanyPoliciesIndex
      links={{
        "contact-details": paths.companyPoliciesPath("contact-details"),
        "profile-picture": paths.companyPoliciesPath("profile-picture"),
        "reporting-lines": paths.companyPoliciesPath("reporting-lines"),
      }}
      summaries={{
        "contact-details": contactSummary,
        "profile-picture": profileSummary("profile_picture"),
        "reporting-lines": profileSummary("manager"),
      }}
    />
  );
}
