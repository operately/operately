import React from "react";
import { useTranslation } from "react-i18next";
import type { ProfilePolicyMemberStatus, ProfilePolicyRequirement } from "../ApiTypes";
import { SecondaryButton } from "../Button";
import * as Forms from "../Forms";
import { Modal } from "../Modal";
import { SwitchToggle } from "../SwitchToggle";
import { PolicyMemberGroups } from "./PolicyMemberGroups";

interface Policy {
  requireManager?: boolean;
  requireProfilePicture?: boolean;
  topLevelMemberIds?: string[];
}

interface Props {
  requirement: ProfilePolicyRequirement;
  required: boolean;
  members: ProfilePolicyMemberStatus[];
  onSave: (policy: Policy) => Promise<void>;
}

export function ProfilePolicySettings(props: Props) {
  const { t, i18n } = useTranslation();
  const names = useProfilePolicyNames();
  const [editing, setEditing] = React.useState(false);
  const list = new Intl.ListFormat(i18n.resolvedLanguage);
  const exemptMembers = props.members.filter((member) => member.topLevel).map((member) => member.fullName);
  const title = names[props.requirement];
  const isManagerPolicy = props.requirement === "manager";

  return (
    <>
      <div className="flex flex-wrap items-start justify-between gap-3">
        <ProfileRequirementToggle
          label={isManagerPolicy ? t("Require a manager") : t("Require a profile picture")}
          testId={isManagerPolicy ? "require-manager-toggle" : "require-profile-picture-toggle"}
          required={props.required}
          onChange={(required) =>
            props.onSave(isManagerPolicy ? { requireManager: required } : { requireProfilePicture: required })
          }
        />
        {isManagerPolicy && (
          <SecondaryButton size="sm" testId="edit-profile-policy" onClick={() => setEditing(true)}>
            {t("Edit exemptions")}
          </SecondaryButton>
        )}
      </div>
      {isManagerPolicy && exemptMembers.length > 0 && (
        <p className="mt-2 flex flex-wrap gap-x-2 text-sm text-content-dimmed">
          <span className="font-medium">{t("Exempt members")}</span>
          <span>{list.format(exemptMembers)}</span>
        </p>
      )}
      {props.required && (
        <PolicyMemberGroups
          members={props.members.map((member) => ({
            ...member,
            missingLabels: member.missingRequirements.includes(props.requirement) ? [title] : [],
          }))}
          missingTitle={t("Missing required profile information")}
          completeTitle={t("Meets profile requirements")}
          testId="profile-policy"
        />
      )}
      {isManagerPolicy && editing && <ReportingLinesForm {...props} onClose={() => setEditing(false)} />}
    </>
  );
}

function ProfileRequirementToggle({
  label,
  testId,
  required,
  onChange,
}: {
  label: string;
  testId: string;
  required: boolean;
  onChange: (required: boolean) => Promise<void>;
}) {
  const { t } = useTranslation();
  const [pendingValue, setPendingValue] = React.useState<boolean | null>(null);
  const [failed, setFailed] = React.useState(false);

  async function save(nextValue: boolean) {
    setPendingValue(nextValue);
    setFailed(false);
    try {
      await onChange(nextValue);
    } catch {
      setFailed(true);
    } finally {
      setPendingValue(null);
    }
  }

  return (
    <div className="space-y-2">
      <SwitchToggle
        label={label}
        testId={testId}
        value={pendingValue ?? required}
        setValue={(nextValue) => void save(nextValue)}
        disabled={pendingValue !== null}
      />
      {failed && <Forms.ErrorMessage error={t("Could not save profile requirements. Try again.")} />}
    </div>
  );
}

function ReportingLinesForm({ members, onSave, onClose }: Pick<Props, "members" | "onSave"> & { onClose: () => void }) {
  const { t, i18n } = useTranslation();

  const form = Forms.useForm({
    fields: {
      topLevelMemberIds: members.filter((member) => member.topLevel).map((member) => member.id),
      search: "",
    },
    submit: async () => {
      try {
        await onSave({
          topLevelMemberIds: form.values.topLevelMemberIds,
        });
        onClose();
        return true;
      } catch {
        form.actions.addErrors({ policy: t("Could not save profile requirements. Try again.") });
        return false;
      }
    },
    cancel: onClose,
  });

  const search = form.values.search.trim().toLocaleLowerCase(i18n.resolvedLanguage);
  const memberOptions = members
    .filter((member) => member.fullName.toLocaleLowerCase(i18n.resolvedLanguage).includes(search))
    .map((member) => ({ value: member.id, label: member.fullName }));
  const busy = form.state !== "idle";

  return (
    <Modal
      isOpen
      onClose={busy ? () => undefined : onClose}
      title={t("Edit exemptions")}
      size="small"
      testId="profile-policy-modal"
    >
      <Forms.Form form={form} className="space-y-4" preventSubmitOnEnter>
        <fieldset className="space-y-3" disabled={busy}>
          <p className="text-sm text-content-dimmed">{t("Select the members who can leave their manager unset.")}</p>
          <Forms.FieldGroup>
            <Forms.TextInput field="search" label={t("Search people")} />
            <div className="max-h-44 overflow-y-auto">
              <Forms.CheckboxInput field="topLevelMemberIds" label={t("Exempt members")} options={memberOptions} />
              {memberOptions.length === 0 && <p className="text-sm text-content-dimmed">{t("None")}</p>}
            </div>
          </Forms.FieldGroup>
        </fieldset>
        <Forms.FormError message={form.errors.policy} />
        <Forms.Submit disabled={busy} cancelDisabled={busy} />
      </Forms.Form>
    </Modal>
  );
}

export function useProfilePolicyNames(): Record<ProfilePolicyRequirement, string> {
  const { t } = useTranslation();
  return { manager: t("Manager"), profile_picture: t("Profile picture") };
}
