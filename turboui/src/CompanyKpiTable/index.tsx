import React from "react";
import { useTranslation } from "react-i18next";

import type { CompanyKpiRow, WorkMapKpi } from "../ApiTypes";
import { AvatarWithName } from "../Avatar";
import { UnstyledButton } from "../Button/UnstalyedButton";
import { tn } from "../i18n";
import type { FormattedTimePreferences } from "../FormattedTime";
import { BlackLink, Link } from "../Link";
import { KpiDate, KpiFormattingProvider, useKpiFormatting } from "../SpaceKpisPage/formatting";
import { KpiSparkline } from "../SpaceKpisPage/KpiSparkline";
import { formatCadence, fromIsoDate } from "../SpaceKpisPage/utils";
import { IconChartLine, IconChevronDown, IconChevronRight, IconFolderFilled, IconGoalPlain, IconPin } from "../icons";
import { KpiPinButton } from "../WorkMapV2/KpiPinButton";
import { formatNumber } from "../utils/formatting";

export interface CompanyKpiTableProps {
  kpis: CompanyKpiRow[];
  totalCount: number;
  spaceCount: number;
  pinnedCount: number;
  pinning?: {
    isPinned: (id: string) => boolean;
    full: boolean;
    toggle: (kpi: WorkMapKpi) => void;
  };
  showPinnedCount?: boolean;
  emptyMessage?: string;
  workMapV2Enabled?: boolean;
  formattedTimePreferences: FormattedTimePreferences;
  kpiPath: (kpi: WorkMapKpi) => string;
  goalPath: (goalId: string) => string;
}

function groupBySpace(rows: CompanyKpiRow[]) {
  const groups = new Map<string, { id: string; name: string; rows: CompanyKpiRow[] }>();
  for (const row of rows) {
    const { spaceId, spaceName } = row.kpi;
    const group = groups.get(spaceId);
    if (group) group.rows.push(row);
    else groups.set(spaceId, { id: spaceId, name: spaceName, rows: [row] });
  }
  return Array.from(groups.values());
}

export function CompanyKpiTable(props: CompanyKpiTableProps) {
  const { t } = useTranslation();
  if (!props.workMapV2Enabled) return null;

  const { kpis, totalCount, spaceCount, pinnedCount, formattedTimePreferences, kpiPath, goalPath } = props;
  const locale = formattedTimePreferences.locale;

  return (
    <KpiFormattingProvider value={formattedTimePreferences}>
      <div className="min-w-0 space-y-3">
        {props.showPinnedCount !== false && <CompanyKpiPinnedCount count={pinnedCount} locale={locale} />}
        {totalCount === 0 ? (
          <p className="rounded-lg border border-stroke-base px-4 py-8 text-center text-sm text-content-dimmed">
            {props.emptyMessage ?? t("No matching KPIs")}
          </p>
        ) : (
          <div className="overflow-x-auto rounded-lg border border-stroke-base">
            <table aria-label={t("KPIs")} className="w-full min-w-[54rem] border-collapse text-left text-sm">
              <thead className="border-b border-stroke-base bg-surface-dimmed text-xs text-content-dimmed">
                <tr>
                  {[
                    t("KPI"),
                    t("Latest reading"),
                    t("Recent readings"),
                    t("Cadence"),
                    t("Champion"),
                    t("Active goals"),
                    t("Work Map"),
                  ].map((label) => (
                    <th key={label} scope="col" className="px-4 py-2 font-medium">
                      {label}
                    </th>
                  ))}
                </tr>
              </thead>
              {groupBySpace(kpis).map(({ id, name, rows }) => (
                <SpaceRows
                  key={id}
                  name={name}
                  rows={rows}
                  pinning={props.pinning}
                  countLabel={
                    kpis.length === totalCount
                      ? kpiCount(rows.length, locale)
                      : t("{{total}} on this page", { total: formatNumber(rows.length, locale) })
                  }
                  kpiPath={kpiPath}
                  goalPath={goalPath}
                />
              ))}
            </table>
          </div>
        )}
        <div className="text-xs text-content-dimmed">
          <span data-test-id="total-kpi-count">{kpiCount(totalCount, locale)}</span> ·{" "}
          <span data-test-id="total-space-count">
            {tn("{{total}} space", "{{total}} spaces", spaceCount, { total: formatNumber(spaceCount, locale) })}
          </span>
        </div>
      </div>
    </KpiFormattingProvider>
  );
}

export function CompanyKpiPinnedCount({ count, locale }: { count: number; locale: string }) {
  const { t } = useTranslation();
  return (
    <div className="flex items-center justify-end gap-1.5 text-xs text-content-dimmed" data-test-id="pinned-kpi-count">
      <IconPin size={14} aria-hidden />
      {t("{{total}} pinned to Work Map", { total: formatNumber(count, locale) })}
    </div>
  );
}

function kpiCount(count: number, locale: string) {
  return tn("{{total}} KPI", "{{total}} KPIs", count, { total: formatNumber(count, locale) });
}

type RowControls = Pick<CompanyKpiTableProps, "kpiPath" | "goalPath" | "pinning">;

function SpaceRows({
  name,
  rows,
  countLabel,
  pinning,
  kpiPath,
  goalPath,
}: { name: string; rows: CompanyKpiRow[]; countLabel: string } & RowControls) {
  const [expanded, setExpanded] = React.useState(true);
  const Chevron = expanded ? IconChevronDown : IconChevronRight;
  return (
    <tbody aria-label={name}>
      <tr className="border-y border-stroke-base bg-surface-dimmed">
        <th scope="rowgroup" colSpan={7} className="px-4 py-1.5">
          <UnstyledButton
            className="flex items-center gap-2 text-sm font-semibold"
            aria-expanded={expanded}
            onClick={() => setExpanded(!expanded)}
          >
            <Chevron size={12} aria-hidden />
            <IconFolderFilled size={15} className="text-content-dimmed" aria-hidden />
            {name} <span className="text-xs font-normal text-content-dimmed">{countLabel}</span>
          </UnstyledButton>
        </th>
      </tr>
      {expanded &&
        rows.map((row) => (
          <KpiRow key={row.kpi.id} row={row} pinning={pinning} kpiPath={kpiPath} goalPath={goalPath} />
        ))}
    </tbody>
  );
}

function KpiRow({ row, kpiPath, goalPath, pinning }: { row: CompanyKpiRow } & RowControls) {
  const { t } = useTranslation();
  const { formatValue } = useKpiFormatting();
  const { kpi, champion, activeGoals } = row;
  const pinned = pinning ? pinning.isPinned(kpi.id) : row.pinned;

  const pinLabel = pinned ? t("Pinned to company Work Map") : t("Not pinned to company Work Map");
  return (
    <tr className="border-b border-stroke-dimmed last:border-0">
      <th scope="row" className="px-4 py-3 font-medium">
        <div className="flex items-center gap-1.5">
          <span className="shrink-0 rounded bg-callout-success-bg p-1 text-callout-success-content">
            <IconChartLine size={16} aria-hidden />
          </span>
          <BlackLink to={kpiPath(kpi)} underline="hover">
            {kpi.name}
          </BlackLink>
        </div>
      </th>
      <td className="px-4 py-3">
        {kpi.value === null ? (
          <span className="text-content-dimmed">{t("No readings yet")}</span>
        ) : (
          <>
            <div className="font-medium tabular-nums">{formatValue(kpi.value, kpi.unit)}</div>
            {kpi.period && (
              <KpiDate time={fromIsoDate(kpi.period)} className="whitespace-nowrap text-xs text-content-dimmed" />
            )}
          </>
        )}
      </td>
      <td className="px-4 py-3 text-xs text-content-dimmed">
        <ReadingHistory kpi={kpi} />
      </td>
      <td className="px-4 py-3">{formatCadence(kpi.cadence)}</td>
      <td className="px-4 py-3">
        {champion ? (
          <AvatarWithName person={champion} size="tiny" textSize="small" />
        ) : (
          <span className="text-content-dimmed">{t("No champion")}</span>
        )}
      </td>
      <td className="px-4 py-3">
        {activeGoals.length ? (
          <ul className="space-y-1">
            {activeGoals.map((goal) => (
              <li key={goal.id} className="flex items-center gap-1.5">
                <IconGoalPlain size={14} className="shrink-0 text-content-dimmed" />
                <Link to={goalPath(goal.id)}>{goal.name}</Link>
              </li>
            ))}
          </ul>
        ) : (
          <span className="text-content-dimmed">{t("No active goal")}</span>
        )}
      </td>
      <td className="px-4 py-3">
        {pinning ? (
          <KpiPinButton
            kpi={kpi}
            pinned={pinned}
            atLimit={!pinned && pinning.full}
            onToggle={pinning.toggle}
          />
        ) : (
          <span
            role="img"
            title={pinLabel}
            aria-label={pinLabel}
            className={`inline-flex rounded p-1.5 ${pinned ? "bg-surface-accent text-link-base" : "text-content-subtle"}`}
          >
            <IconPin size={15} aria-hidden />
          </span>
        )}
      </td>
    </tr>
  );
}

function ReadingHistory({ kpi }: { kpi: WorkMapKpi }) {
  const { t } = useTranslation();
  const { formatValue, locale } = useKpiFormatting();
  const values = kpi.recentValues;
  if (values.length === 0) return <span aria-hidden>—</span>;
  if (values.length === 1) return <>{t("One reading")}</>;

  return (
    <>
      <KpiSparkline entries={values.map((value) => ({ value }))} width={80} height={24} />
      <span className="sr-only">
        {new Intl.ListFormat(locale).format(values.map((value) => formatValue(value, kpi.unit)))}
      </span>
    </>
  );
}
