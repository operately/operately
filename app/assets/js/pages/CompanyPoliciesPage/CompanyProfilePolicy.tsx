import React from "react";
import { useTranslation } from "react-i18next";
import { Forms, ProfilePolicySettings, SecondaryButton } from "turboui";
import type { ProfilePolicyRequirement } from "@/api";
import { useProfilePolicySettings, useSaveProfilePolicy } from "@/models/companies/profilePolicy";

export function CompanyProfilePolicy({ requirement }: { requirement: ProfilePolicyRequirement }) {
  const { t } = useTranslation();
  const { data, isError, isFetching, refetch } = useProfilePolicySettings();
  const { mutateAsync } = useSaveProfilePolicy();

  if (data) {
    return (
      <ProfilePolicySettings
        requirement={requirement}
        required={requirement === "manager" ? data.requireManager : data.requireProfilePicture}
        members={data.members}
        onSave={async (policy) => {
          await mutateAsync(policy);
        }}
      />
    );
  }

  if (isError) {
    return (
      <div className="flex flex-wrap items-center gap-3">
        <Forms.ErrorMessage error={t("Could not load profile requirements.")} />
        <SecondaryButton size="sm" loading={isFetching} onClick={() => void refetch()}>
          {t("Try again")}
        </SecondaryButton>
      </div>
    );
  }

  return <p className="text-sm text-content-dimmed">{t("Loading...")}</p>;
}
