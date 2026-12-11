import React from "react";
import { useTranslation } from "react-i18next";
import { ContactPolicyMemberList, ContactPolicySettings, ContentListSkeleton, Forms, SecondaryButton } from "turboui";
import { useContactPolicy, useContactPolicyStatuses, useSaveContactPolicy } from "@/models/companies/contactPolicy";

export function CompanyContactPolicy() {
  const { t } = useTranslation();
  const { data, isError, isFetching, refetch } = useContactPolicy();
  const { mutateAsync } = useSaveContactPolicy();

  if (!data) {
    if (isError) {
      return (
        <div className="flex flex-wrap items-center gap-3">
          <Forms.ErrorMessage error={t("Could not load contact requirements.")} />
          <SecondaryButton size="sm" loading={isFetching} onClick={() => void refetch()}>
            {t("Try again")}
          </SecondaryButton>
        </div>
      );
    }
    return <p className="text-sm text-content-dimmed">{t("Loading...")}</p>;
  }

  return (
    <>
      <ContactPolicySettings
        requiredTypes={data.requiredTypes}
        onSave={async (requiredTypes) => {
          await mutateAsync({ requiredTypes });
        }}
      />
      {data.requiredTypes.length > 0 && <ContactPolicyStatus />}
    </>
  );
}

function ContactPolicyStatus() {
  const { t } = useTranslation();
  const { data, isError, isFetching, refetch } = useContactPolicyStatuses();

  if (isError && !data) {
    return (
      <div className="mt-8 flex flex-wrap items-center gap-3">
        <Forms.ErrorMessage error={t("Could not load contact policy status.")} />
        <SecondaryButton size="sm" loading={isFetching} onClick={() => void refetch()}>
          {t("Try again")}
        </SecondaryButton>
      </div>
    );
  }

  if (!data)
    return (
      <div className="mt-8">
        <ContentListSkeleton />
      </div>
    );
  return <ContactPolicyMemberList members={data.members} />;
}
