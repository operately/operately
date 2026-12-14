import React from "react";
import { useTranslation } from "react-i18next";

import type { ProfileContactMethodInput, ProfileContactMethodType } from "../ApiTypes";
import { FieldGroup, Form, SelectBox, Submit, TextInput, useForm } from "../Forms";
import { Modal } from "../Modal";
import { isGitHubUsername } from "./contactMethodLink";
import { useContactMethodNames } from "./useContactMethodNames";

interface Props {
  initial?: ProfileContactMethodInput;
  busy?: boolean;
  onClose: () => void;
  onSave: (method: ProfileContactMethodInput) => Promise<void>;
}

const defaultMethod: ProfileContactMethodInput = {
  type: "phone",
  label: "",
  value: "",
  visibility: "company",
};

const profileLinkExamples = {
  slack: "https://app.slack.com/team/U12345678",
  linkedin: "https://www.linkedin.com/in/alex",
  x: "https://x.com/alex",
};

export function ContactMethodForm({ initial, busy, onClose, onSave }: Props) {
  const { t } = useTranslation();
  const contactNames = useContactMethodNames();
  const form = useForm({
    fields: { ...(initial ?? defaultMethod) },
    cancel: onClose,
    validate: (addError) => {
      if (form.values.type === "github" && !isGitHubUsername(form.values.value.trim().replace(/^@/, ""))) {
        addError("value", t("Enter just your GitHub username, like alex-dev."));
      }
    },
    submit: async () => {
      await onSave({
        ...form.values,
        label: form.values.label.trim(),
        value: form.values.value.trim(),
      });
    },
  });

  const typeOptions = Object.entries(contactNames).map(([value, label]) => ({ value, label }));
  const { label, placeholder, inputMode } = useContactValueField(form.values.type);

  const { removeErrors } = form.actions;
  React.useEffect(() => {
    removeErrors(["value"]);
  }, [form.values.type, removeErrors]);

  const close = () => {
    if (!busy) onClose();
  };

  return (
    <Modal
      isOpen
      trapFocus
      onClose={close}
      closeOnBackdropClick={false}
      title={initial ? t("Edit contact method") : t("Add contact method")}
      size="small"
      testId="contact-method-form"
    >
      <Form form={form}>
        <FieldGroup>
          <SelectBox
            field="type"
            label={t("Contact type")}
            options={typeOptions}
            searchable={false}
            portalMenu
            maxMenuHeight={384}
          />
          <TextInput
            field="value"
            label={label}
            placeholder={placeholder}
            inputMode={inputMode}
            maxLength={2048}
            required
          />
          <TextInput
            field="label"
            label={t("Label (optional)")}
            placeholder={contactNames[form.values.type]}
            maxLength={100}
          />
        </FieldGroup>
        <Submit submitOnEnter disabled={busy} cancelDisabled={busy} containerClassName="mt-4" />
      </Form>
    </Modal>
  );
}

function useContactValueField(type: ProfileContactMethodType) {
  const { t } = useTranslation();

  switch (type) {
    case "phone":
      return { label: t("Phone number"), placeholder: "+1 415 555 0132", inputMode: "tel" } as const;
    case "email":
      return { label: t("Email address"), placeholder: "alex@example.com", inputMode: "email" } as const;
    case "slack":
    case "linkedin":
    case "x":
      return {
        label: t("Profile link"),
        placeholder: profileLinkExamples[type],
        inputMode: "url",
      } as const;
    case "whatsapp":
    case "signal":
      return { label: t("Phone number or link"), placeholder: "+1 415 555 0132" };
    case "telegram":
      return { label: t("Username or link"), placeholder: "@alex" };
    case "discord":
      return { label: t("Username or link"), placeholder: "alex" };
    case "microsoft_teams":
      return { label: t("Email address or link"), placeholder: "alex@example.com" };
    case "github":
      return { label: t("GitHub username"), placeholder: "alex-dev" };
    case "other":
      return { label: t("Contact details") };
  }
}
