import React from "react";
import { useLocation, useNavigate } from "react-router";
import { ContactPolicyReminder } from "turboui";
import { useMe } from "@/contexts/CurrentCompanyContext";
import { contactDetailsAnchor, useContactPolicy } from "@/models/companies/contactPolicy";
import { useMyProfilePolicy } from "@/models/companies/profilePolicy";
import { usePaths } from "@/routes/paths";

export function ContactPolicyBanner() {
  const me = useMe();
  const paths = usePaths();
  const navigate = useNavigate();
  const { pathname } = useLocation();
  const canEditProfile = me?.permissions?.canEditProfile ?? false;
  const { data } = useContactPolicy(canEditProfile);
  const profile = useMyProfilePolicy(canEditProfile);

  if (!me || !canEditProfile) return null;

  const editPath = paths.profileEditPath(me.id);
  if (pathname === editPath) return null;

  const missingProfileRequirements = profile.data?.missingRequirements ?? [];
  return (
    <ContactPolicyReminder
      missingTypes={data?.missingTypes ?? []}
      missingProfileRequirements={missingProfileRequirements}
      onEditProfile={missingProfileRequirements.length ? () => void navigate(editPath) : undefined}
      editPath={missingProfileRequirements.length ? undefined : `${editPath}#${contactDetailsAnchor}`}
    />
  );
}
