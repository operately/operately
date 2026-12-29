import * as React from "react";
import { isAxiosError } from "axios";
import { useTranslation } from "react-i18next";
import { Forms, PageSection, PrimaryButton, SecondaryButton, SwitchToggle } from "turboui";

import type { GetSecurityAlertSettingsResult } from "@/ee/admin_api";
import { useSendTestSecurityAlert, useUpdateSecurityAlertSettings } from "@/ee/models/emailSettingsLifecycle";
import { StatusMessage } from "@/ee/components/StatusMessage";

interface Draft {
  original: GetSecurityAlertSettingsResult;
  enabled: boolean;
  recipients: string;
}

export function SecurityAlertsSection({ settings }: { settings: GetSecurityAlertSettingsResult }) {
  const { t } = useTranslation();
  const update = useUpdateSecurityAlertSettings();
  const test = useSendTestSecurityAlert();
  const [draft, setDraft] = React.useState<Draft | null>(null);
  const saved = { original: settings, enabled: settings.enabled, recipients: settings.recipients.join(", ") };
  const values = draft ?? saved;
  const changed = values.enabled !== saved.enabled || values.recipients !== saved.recipients;
  const busy = update.isPending || test.isPending;

  function edit(next: Partial<Draft>) {
    update.reset();
    test.reset();
    setDraft({ ...values, ...next });
  }

  function save() {
    const recipients = values.recipients
      .split(",")
      .map((address) => address.trim())
      .filter(Boolean);
    update.mutate(
      {
        enabled: values.enabled,
        recipients,
        expectedEnabled: values.original.enabled,
        expectedRecipients: values.original.recipients,
      },
      { onSuccess: () => setDraft(null) },
    );
  }

  function sendTest() {
    update.reset();
    test.mutate({});
  }

  return (
    <div className="mt-12">
      <PageSection
        title={t("Security alerts")}
        subtitle={t(
          "Notify recipients when an account is flagged, suspended, or banned, or when restrictions increase.",
        )}
        actions={
          <SecondaryButton
            size="sm"
            testId="send-test-alert"
            onClick={sendTest}
            loading={test.isPending}
            disabled={busy || changed || settings.recipients.length === 0}
          >
            {t("Send test alert")}
          </SecondaryButton>
        }
      >
        <Forms.FieldGroup>
          <SwitchToggle
            label={t("Enable security alerts")}
            testId="security-alerts-enabled"
            value={values.enabled}
            disabled={busy}
            setValue={(enabled) => edit({ enabled })}
          />
          <Forms.InputField field="alert-recipients" label={t("Recipients")}>
            <Forms.Input
              id="alert-recipients"
              testId="alert-recipients"
              disabled={busy}
              value={values.recipients}
              placeholder={t("Separate email addresses with commas")}
              onChange={(event) => edit({ recipients: event.target.value })}
            />
          </Forms.InputField>
        </Forms.FieldGroup>
        <p className="mt-2 text-sm text-content-dimmed">
          {t("Save recipients before sending a test alert. Tests work even when alerts are off.")}
        </p>
        <div role="status" data-test-id={test.isSuccess ? "test-alert-queued" : undefined}>
          {update.isSuccess && <StatusMessage tone="success">{t("Security alert settings saved.")}</StatusMessage>}
          {test.isSuccess && <StatusMessage tone="success">{t("Test alert queued.")}</StatusMessage>}
          {update.isError && (
            <StatusMessage tone="error">
              {errorMessage(update.error, t("Failed to save security alerts."))}
            </StatusMessage>
          )}
          {test.isError && (
            <StatusMessage tone="error">{errorMessage(test.error, t("Failed to send test email."))}</StatusMessage>
          )}
        </div>
        <PrimaryButton
          size="sm"
          className="mt-8"
          testId="save-security-alerts"
          onClick={save}
          loading={update.isPending}
          disabled={!changed || busy}
        >
          {t("Save changes")}
        </PrimaryButton>
      </PageSection>
    </div>
  );
}

function errorMessage(error: unknown, fallback: string) {
  return isAxiosError(error) && error.response?.status === 400 ? (error.response.data?.message ?? fallback) : fallback;
}
