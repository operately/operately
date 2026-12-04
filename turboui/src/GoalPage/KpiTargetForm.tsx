import React from "react";
import { useTranslation } from "react-i18next";
import type { Kpi, WorkMapKpi } from "../ApiTypes";
import { PrimaryButton, SecondaryButton } from "../Button";
import { DateField, DateDisplay } from "../DateField";
import { Dropdown } from "../FormElements/Dropdown";
import { Form, Input, InputField, TextInput, useForm } from "../Forms";
import type { GoalTargetList } from "../GoalTargetList";
import { SwitchToggle } from "../SwitchToggle";
import { Trans } from "../Translate";
import { formatShortDate, fromIsoDate } from "../SpaceKpisPage/utils";
import { formatValueAndUnit } from "../utils/goalTargetProgress";
import { KpiTargetPicker } from "./KpiTargetPicker";

type Source = { id: string; name: string; spaceName?: string };
type Search = { query: string; offset: number };
export interface KpiTargetEditor {
  search: (input: Search | null) => void;
  picker:
    (Search & { items: WorkMapKpi[]; hasMore: boolean; loading: boolean; error: boolean; retry: () => void }) | null;
  open: (source: Source, target?: GoalTargetList.Target) => void;
  close: () => void;
  selection: {
    source: Source;
    target?: GoalTargetList.Target;
    keepBaseline: boolean;
    kpi?: Kpi;
    error: boolean;
    retry: () => void;
  } | null;
  save: (
    input: {
      name: string;
      baselineEntryId?: string;
      percentageChange?: number;
      targetValue?: number;
    },
    createMore: boolean,
  ) => Promise<void>;
}

type Change = "increase" | "decrease" | "absolute";

export function KpiTargetForm({
  editor,
  dueDate,
  locale,
  createMore,
  setCreateMore,
}: {
  editor: KpiTargetEditor;
  dueDate: DateField.ContextualDate | null;
  locale: string;
  createMore: boolean;
  setCreateMore: (value: boolean) => void;
}) {
  const { t } = useTranslation();
  const selection = editor.selection;
  const panel = React.useRef<HTMLDivElement>(null);
  React.useEffect(() => {
    panel.current?.focus();
  }, [selection?.source.id, selection?.target?.id]);
  if (!selection) return null;

  const { source, kpi, error, target } = selection;
  return (
    <div
      className="my-4 rounded-lg border border-surface-outline p-4 shadow-lg sm:px-6 sm:py-5"
      ref={panel}
      tabIndex={-1}
      role="region"
      aria-label={t("Link KPI")}
      data-test-id="kpi-target-form"
    >
      <div className="mb-3">
        <div className="mb-1 text-sm font-semibold">{t("KPI")}</div>
        <KpiTargetPicker
          editor={editor}
          target={target}
          label={[kpi?.name ?? source.name, source.spaceName].filter(Boolean).join(" · ")}
        />
      </div>
      {(error || !kpi) && (
        <div className="flex items-center gap-2 text-sm">
          {error ? (
            <>
              <span role="alert">{t("Couldn’t load KPIs")}</span>
              <SecondaryButton size="xs" onClick={selection.retry}>
                {t("Retry")}
              </SecondaryButton>
            </>
          ) : (
            <span role="status">{t("Loading…")}</span>
          )}
          {!kpi && (
            <SecondaryButton size="xs" onClick={editor.close}>
              {t("Cancel")}
            </SecondaryButton>
          )}
        </div>
      )}
      {kpi && (
        <ReadingFields
          key={`${source.id}:${target?.id ?? "new"}`}
          kpi={kpi}
          target={target}
          keepBaseline={selection.keepBaseline}
          editor={editor}
          dueDate={dueDate}
          locale={locale}
          createMore={createMore}
          setCreateMore={setCreateMore}
        />
      )}
    </div>
  );
}

function ReadingFields({
  kpi,
  target,
  keepBaseline,
  editor,
  dueDate,
  locale,
  createMore,
  setCreateMore,
}: {
  kpi: Kpi;
  target?: GoalTargetList.Target;
  keepBaseline: boolean;
} & React.ComponentProps<typeof KpiTargetForm>) {
  const { t } = useTranslation();
  const entries = [...(kpi.entries ?? [])].reverse();
  // The saved baseline can survive a correction or deletion of the original entry.
  const saved =
    keepBaseline && target?.baselinePeriod
      ? { id: "saved", value: target.from, period: target.baselinePeriod, unit: target.unit }
      : null;
  const readings = [...(saved ? [saved] : []), ...entries.map((e) => ({ ...e, unit: kpi.unit }))];
  const [readingId, setReadingId] = React.useState(readings[0]?.id ?? "");
  const reading = readings.find((entry) => entry.id === readingId);
  const [change, setChange] = React.useState<Change>(target || reading?.value === 0 ? "absolute" : "increase");
  const [saveError, setSaveError] = React.useState(false);
  const absolute = change === "absolute" || reading?.value === 0;
  const form = useForm({
    fields: { amount: target ? String(target.to) : "", name: target?.name ?? kpi.name },
    validate: (addError) => {
      if (objective === null)
        addError(
          "amount",
          absolute
            ? t("Enter a target value different from the starting reading.")
            : t("Enter a percentage greater than zero."),
        );
    },
    submit: async () => {
      if (!reading || objective === null) return false;
      setSaveError(false);
      await editor.save(
        {
          name: form.values.name.trim(),
          baselineEntryId: reading.id === "saved" ? undefined : reading.id,
          ...(absolute ? { targetValue: objective } : { percentageChange: percent }),
        },
        !target && createMore,
      );
      return true;
    },
    onError: () => setSaveError(true),
  });
  const amount = Number(form.values.amount);
  const percent = change === "decrease" ? -amount : amount;
  const objective = targetValue(reading?.value, form.values.amount, absolute, percent);
  const changes: { id: Change; name: string }[] = [
    ...(reading?.value === 0
      ? []
      : [
          { id: "increase" as const, name: t("Increase by") },
          { id: "decrease" as const, name: t("Decrease by") },
        ]),
    { id: "absolute", name: t("Set value") },
  ];

  return (
    <Form form={form} className="space-y-3">
      {(target || kpi.name.length > 255) && <TextInput field="name" label={t("Name")} required maxLength={255} />}
      {readings.length === 0 ? (
        <p role="status" className="text-sm">
          {t("Log a KPI reading before adding it as a target.")}
        </p>
      ) : (
        <div className="grid gap-3 text-sm sm:grid-cols-[2fr_1fr_1fr]">
          <InputField field="kpi-start" label={t("Starting reading")}>
            <Dropdown
              id="kpi-start"
              value={readingId}
              testId="kpi-start"
              onSelect={(option) => setReadingId(option.id)}
              items={readings.map((entry) => {
                const label =
                  formatValueAndUnit(entry.value, entry.unit, locale) +
                  " · " +
                  formatShortDate(fromIsoDate(entry.period), { locale, withYear: true });
                return {
                  id: entry.id,
                  name: entry.id === "saved" ? t("{{reading}} (saved baseline)", { reading: label }) : label,
                };
              })}
            />
          </InputField>
          <InputField field="kpi-change" label={t("Change")}>
            <Dropdown
              id="kpi-change"
              testId="kpi-change"
              items={changes}
              value={absolute ? "absolute" : change}
              onSelect={(option) => setChange(option.id)}
            />
          </InputField>
          <InputField
            field="kpi-amount"
            label={
              absolute ? t("Target value") : change === "increase" ? t("Target increase (%)") : t("Target decrease (%)")
            }
            error={form.errors.amount}
          >
            <Input
              id="kpi-amount"
              field="kpi-amount"
              testId="kpi-amount"
              type="number"
              step="any"
              error={!!form.errors.amount}
              value={form.values.amount}
              onChange={(event) => form.actions.setValue("amount", event.target.value)}
            />
          </InputField>
        </div>
      )}
      {objective !== null && reading && (
        <p aria-live="polite" data-test-id="kpi-target-preview" className="text-sm text-content-dimmed">
          {dueDate ? (
            <Trans
              i18nKey="The target is {{value}} by <date/>."
              values={{ value: formatValueAndUnit(objective, reading.unit, locale) }}
              components={{ date: <DateDisplay date={dueDate} locale={locale} /> }}
            />
          ) : (
            t("The target is {{value}}.", { value: formatValueAndUnit(objective, reading.unit, locale) })
          )}{" "}
          {t("New KPI readings update this target automatically.")}
        </p>
      )}
      {saveError && (
        <div role="alert" className="text-sm text-content-error">
          {t("Something went wrong. Please try again.")}
        </div>
      )}
      <div className="flex flex-wrap items-center justify-end gap-2 pt-1">
        {!target && (
          <div className="mr-auto">
            <SwitchToggle value={createMore} setValue={setCreateMore} label={t("Create more")} />
          </div>
        )}
        <SecondaryButton size="xs" type="button" disabled={form.state === "submitting"} onClick={editor.close}>
          {t("Cancel")}
        </SecondaryButton>
        <PrimaryButton
          size="xs"
          type="submit"
          testId="save-kpi-target"
          disabled={!reading}
          loading={form.state === "submitting"}
        >
          {target ? t("Save") : t("Add Target")}
        </PrimaryButton>
      </div>
    </Form>
  );
}

function targetValue(baseline: number | undefined, input: string, absolute: boolean, percent: number): number | null {
  if (baseline === undefined || !input.trim()) return null;
  if (!absolute && Number(input) <= 0) return null;
  const value = absolute ? Number(input) : baseline + (Math.abs(baseline) * percent) / 100;
  return Number.isFinite(value) && value !== baseline ? value : null;
}
