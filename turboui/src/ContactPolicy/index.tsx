import React from "react";
import { useTranslation } from "react-i18next";

import type { ContactPolicyMemberStatus, ProfileContactMethodType, ProfilePolicyRequirement } from "../ApiTypes";
import { SecondaryButton } from "../Button";
import { WarningCallout } from "../Callouts";
import * as Forms from "../Forms";
import { IconUser } from "../icons";
import { Link } from "../Link";
import { Modal } from "../Modal";
import { useContactMethodNames } from "../ProfileContactDetails/useContactMethodNames";
import { PolicyMemberGroups } from "./PolicyMemberGroups";
import { useProfilePolicyNames } from "./ProfilePolicySettings";

interface SettingsProps {
  requiredTypes: ProfileContactMethodType[];
  onSave: (types: ProfileContactMethodType[]) => Promise<void>;
}

export function ContactPolicySettings({ requiredTypes, onSave }: SettingsProps) {
  const { t } = useTranslation();
  const [open, setOpen] = React.useState(false);
  const summary = useContactTypeList(requiredTypes);

  return (
    <div className="flex flex-wrap items-center justify-between gap-3">
      <p className="text-sm text-content-dimmed">{summary || t("No contact methods required.")}</p>
      <SecondaryButton size="sm" testId="edit-contact-policy" onClick={() => setOpen(true)}>
        {t("Edit requirements")}
      </SecondaryButton>
      {open && <ContactPolicyForm requiredTypes={requiredTypes} onSave={onSave} onClose={() => setOpen(false)} />}
    </div>
  );
}

function ContactPolicyForm({ requiredTypes, onSave, onClose }: SettingsProps & { onClose: () => void }) {
  const { t } = useTranslation();
  const names = usePolicyContactNames();
  const form = Forms.useForm({
    fields: { requiredTypes },
    submit: async () => {
      try {
        await onSave(form.values.requiredTypes);
        onClose();
        return true;
      } catch {
        form.actions.addErrors({ policy: t("Could not save contact requirements. Try again.") });
        return false;
      }
    },
    cancel: onClose,
  });

  return (
    <Modal
      isOpen
      onClose={form.state === "idle" ? onClose : () => undefined}
      title={t("Contact requirements")}
      size="small"
      testId="contact-policy-modal"
    >
      <Forms.Form form={form} className="space-y-4">
        <p className="text-sm text-content-dimmed">
          {t("Choose which contact methods members must share with the company in their profile.")}
        </p>
        <fieldset disabled={form.state !== "idle"}>
          <Forms.FieldGroup>
            <Forms.CheckboxInput
              field="requiredTypes"
              label={t("Required contact methods")}
              options={Object.entries(names).map(([value, label]) => ({ value, label }))}
            />
          </Forms.FieldGroup>
        </fieldset>
        <Forms.FormError message={form.errors.policy} />
        <Forms.Submit
          containerClassName="flex-row-reverse justify-start"
          disabled={form.state !== "idle"}
          cancelDisabled={form.state !== "idle"}
        />
      </Forms.Form>
    </Modal>
  );
}

export function ContactPolicyReminder({
  missingTypes,
  editPath,
  onEditProfile,
  missingProfileRequirements = [],
}: {
  missingProfileRequirements?: ProfilePolicyRequirement[];
  missingTypes: ProfileContactMethodType[];
  editPath?: string;
  onEditProfile?: () => void;
}) {
  const { t, i18n } = useTranslation();
  const contactNames = usePolicyContactNames();
  const profileNames = useProfilePolicyNames();
  const methods = [
    ...missingProfileRequirements.map((type) => profileNames[type]),
    ...missingTypes.map((type) => contactNames[type]),
  ];
  if (methods.length === 0) return null;

  const details = new Intl.ListFormat(i18n.resolvedLanguage).format(methods);
  const title =
    missingProfileRequirements.length > 0
      ? t("Your profile is missing information required by company policy")
      : t("Your profile is missing contact details required by company policy");

  if (onEditProfile || editPath) {
    return (
      <div
        role="status"
        data-test-id="contact-policy-reminder"
        className="bg-callout-warning-bg text-callout-warning-content"
      >
        <div className="mx-auto flex max-w-7xl flex-wrap items-center justify-between gap-x-4 gap-y-1 px-4 py-2 text-sm">
          <div className="flex min-w-0 items-center gap-2">
            <IconUser aria-hidden="true" size={18} className="shrink-0" />
            <p className="flex flex-wrap gap-x-3">
              <span className="font-semibold">{title}</span>
              <span>{details}</span>
            </p>
          </div>
          {onEditProfile ? (
            <SecondaryButton size="xs" onClick={onEditProfile} testId="edit-required-profile-details">
              {t("Edit Profile")}
            </SecondaryButton>
          ) : (
            editPath && (
              <Link to={editPath} className="font-medium" testId="add-required-contact-details">
                {t("Update contact details")}
              </Link>
            )
          )}
        </div>
      </div>
    );
  }

  return (
    <WarningCallout
      testId="contact-policy-profile-reminder"
      message={title}
      description={
        <>
          <p>{t("Add these contact methods to your profile and share them with your company.")}</p>
          <p className="mt-1 font-medium">{details}</p>
        </>
      }
    />
  );
}

export function ContactPolicyMemberList({ members }: { members: ContactPolicyMemberStatus[] }) {
  const { t } = useTranslation();
  const names = usePolicyContactNames();

  return (
    <PolicyMemberGroups
      members={members.map((member) => ({ ...member, missingLabels: member.missingTypes.map((type) => names[type]) }))}
      missingTitle={t("Missing required contact details")}
      completeTitle={t("Meets contact requirements")}
      testId="contact-policy"
    />
  );
}

function useContactTypeList(types: ProfileContactMethodType[]) {
  const { i18n } = useTranslation();
  const names = usePolicyContactNames();
  return new Intl.ListFormat(i18n.resolvedLanguage).format(types.map((type) => names[type]));
}

function usePolicyContactNames() {
  const { t } = useTranslation();
  const names = useContactMethodNames();
  return { ...names, email: t("Work email") };
}
