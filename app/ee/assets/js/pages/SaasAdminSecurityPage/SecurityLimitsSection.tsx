import * as React from "react";
import { isAxiosError } from "axios";
import { useTranslation } from "react-i18next";
import { formatNumber, Forms, PageSection, PrimaryButton, SecondaryButton } from "turboui";

import type { SecurityLimit, SecurityLimits, UpdateSecurityLimitsInput } from "@/ee/admin_api";
import { StatusMessage } from "@/ee/components/StatusMessage";
import { useUpdateSecurityLimits } from "@/ee/models/securityLimitsLifecycle";

type Field = Exclude<keyof UpdateSecurityLimitsInput, "expectedVersion">;
type Values = Record<Field, string>;

interface Rule {
  field: Field;
  label: string;
  consequence: string;
}

interface Draft {
  version: number;
  values: Values;
}

function valuesFor(limits: SecurityLimits, key: "value" | "default"): Values {
  return {
    requestsPerIp: String(limits.requestsPerIp[key]),
    requestsPerAccount: String(limits.requestsPerAccount[key]),
    distinctFailures: String(limits.distinctFailures[key]),
    adminDenials: String(limits.adminDenials[key]),
    internalNetworkBlocks: String(limits.internalNetworkBlocks[key]),
  };
}

function isValid(value: string, rule: SecurityLimit) {
  const number = Number(value);
  return Number.isInteger(number) && number >= rule.minimum && number <= rule.maximum;
}

export function SecurityLimitsSection({ limits }: { limits: SecurityLimits }) {
  const { t } = useTranslation();
  const update = useUpdateSecurityLimits();
  const [draft, setDraft] = React.useState<Draft | null>(null);
  const values = draft?.values ?? valuesFor(limits, "value");

  const rules: Rule[] = [
    {
      field: "requestsPerIp",
      label: t("Requests per IP address per minute"),
      consequence: t("Further requests from this IP address are blocked until the minute ends."),
    },
    {
      field: "requestsPerAccount",
      label: t("Requests per account per minute"),
      consequence: t("Exceeding this limit throttles the account for 5 minutes."),
    },
    {
      field: "distinctFailures",
      label: t("Distinct failed API paths per account per minute"),
      consequence: t("Reaching this limit restricts the account for 1 hour."),
    },
    {
      field: "adminDenials",
      label: t("Denied admin operations per account in 5 minutes"),
      consequence: t("Reaching this limit flags the account for review without blocking access."),
    },
    {
      field: "internalNetworkBlocks",
      label: t("Blocked internal network attempts per account in 5 minutes"),
      consequence: t("Reaching this limit suspends the account for 24 hours."),
    },
  ];

  const changed = hasChanges(values);
  const atDefaults = rules.every(({ field }) => Number(values[field]) === limits[field].default);
  const invalid = rules.some(({ field }) => !isValid(values[field], limits[field]));

  function hasChanges(next: Values) {
    return rules.some(({ field }) => Number(next[field]) !== limits[field].value);
  }

  function edit(next: Values) {
    update.reset();
    setDraft(hasChanges(next) ? { version: draft?.version ?? limits.version, values: next } : null);
  }

  function save() {
    if (!draft || invalid || !changed) return;
    update.mutate(
      {
        expectedVersion: draft.version,
        requestsPerIp: Number(values.requestsPerIp),
        requestsPerAccount: Number(values.requestsPerAccount),
        distinctFailures: Number(values.distinctFailures),
        adminDenials: Number(values.adminDenials),
        internalNetworkBlocks: Number(values.internalNetworkBlocks),
      },
      { onSuccess: () => setDraft(null) },
    );
  }

  const serverError =
    isAxiosError(update.error) && update.error.response?.status === 400
      ? update.error.response.data?.message
      : undefined;

  return (
    <PageSection
      title={t("Rate limits and abuse detection")}
      subtitle={t("Each server counts requests separately. Saved limits apply across all servers without a restart.")}
    >
      <div className="divide-y divide-stroke-dimmed">
        {rules.map(({ field, label, consequence }) => (
          <LimitRow
            key={field}
            field={field}
            label={label}
            consequence={consequence}
            rule={limits[field]}
            value={values[field]}
            disabled={update.isPending}
            onChange={(value) => edit({ ...values, [field]: value })}
          />
        ))}
      </div>
      <div role="status" data-test-id={update.isSuccess ? "security-limits-saved" : undefined}>
        {update.isSuccess && <StatusMessage tone="success">{t("Security limits saved.")}</StatusMessage>}
        {update.isError && (
          <StatusMessage tone="error">{serverError ?? t("Failed to save security limits.")}</StatusMessage>
        )}
      </div>
      <div className="mt-4 flex flex-wrap gap-3">
        <PrimaryButton
          size="sm"
          testId="save-security-limits"
          disabled={!changed || invalid || update.isPending}
          loading={update.isPending}
          onClick={save}
        >
          {t("Save changes")}
        </PrimaryButton>
        <SecondaryButton
          size="sm"
          testId="restore-security-limits"
          disabled={atDefaults || update.isPending}
          onClick={() => edit(valuesFor(limits, "default"))}
        >
          {t("Restore defaults")}
        </SecondaryButton>
      </div>
    </PageSection>
  );
}

interface LimitRowProps extends Rule {
  rule: SecurityLimit;
  value: string;
  disabled: boolean;
  onChange: (value: string) => void;
}

function LimitRow({ field, label, consequence, rule, value, disabled, onChange }: LimitRowProps) {
  const { t, i18n } = useTranslation();
  const id = `limit-${field}`;
  const error = !isValid(value, rule);

  return (
    <div className="flex flex-col gap-2 py-4 first:pt-0 sm:flex-row sm:items-center sm:justify-between sm:gap-6">
      <div>
        <Forms.Label field={id} label={label} />
        <p className="text-sm text-content-dimmed" id={`${id}-description`}>
          {consequence}
        </p>
        {error && (
          <Forms.ErrorMessage
            id={`${id}-error`}
            error={t("Enter a whole number between {{minimum}} and {{maximum}}.", {
              minimum: formatNumber(rule.minimum, i18n.language),
              maximum: formatNumber(rule.maximum, i18n.language),
            })}
          />
        )}
      </div>
      <div className="flex items-center gap-3 sm:flex-col sm:items-end sm:gap-1">
        <div className="w-32">
          <Forms.Input
            id={id}
            field={id}
            testId={id}
            type="number"
            min={rule.minimum}
            max={rule.maximum}
            value={value}
            disabled={disabled}
            error={error}
            aria-describedby={`${id}-description ${id}-default`}
            onChange={(event) => onChange(event.target.value)}
          />
        </div>
        <span className="text-sm text-content-dimmed whitespace-nowrap" id={`${id}-default`}>
          {t("Default: {{value}}", { value: formatNumber(rule.default, i18n.language) })}
        </span>
      </div>
    </div>
  );
}
