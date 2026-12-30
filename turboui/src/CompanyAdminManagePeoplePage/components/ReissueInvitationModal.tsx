import React from "react";
import { useTranslation } from "react-i18next";

import { PrimaryButton } from "../../Button";
import { translationText } from "../../i18n";
import type { CompanyAdminManagePerson } from "../types";
import { InvitationUrl } from "./InvitationUrl";
import { LegacyModal } from "./LegacyModal";

export function ReissueInvitationModal({
  isOpen,
  person,
  onClose,
  onGenerate,
  inviteUrl,
  isGenerated,
  loading,
}: {
  isOpen: boolean;
  person: CompanyAdminManagePerson | null;
  onClose: () => void;
  onGenerate: () => void;
  inviteUrl: string | null;
  isGenerated: boolean;
  loading: boolean;
}) {
  const { t } = useTranslation();
  if (!person) return null;

  return (
    <LegacyModal title={translationText(t("Reissue Invitation"))} isOpen={isOpen} onClose={onClose} size="lg">
      {!isGenerated && (
        <>
          <div>{t("The previous URL will no longer be valid.")}</div>
          <NewInvitationButton onClick={onGenerate} loading={loading} />
        </>
      )}
      {isGenerated && <InvitationUrl url={inviteUrl} personName={person.fullName} />}
    </LegacyModal>
  );
}

function NewInvitationButton({ onClick, loading }: { onClick: () => void; loading: boolean }) {
  const { t } = useTranslation();

  return (
    <div className="flex items-center mt-4">
      <PrimaryButton onClick={onClick} loading={loading} testId="confirm-reissue">
        {t("I understand, create new invitation")}
      </PrimaryButton>
    </div>
  );
}
