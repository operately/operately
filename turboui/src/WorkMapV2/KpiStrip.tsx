import React from "react";
import { useTranslation } from "react-i18next";
import type { WorkMapKpi } from "../ApiTypes";
import { UnstyledButton } from "../Button/UnstalyedButton";
import type { FormattedTimePreferences } from "../FormattedTime";
import { BlackLink, DimmedActionLink, Link } from "../Link";
import { IconChartLine, IconChevronRight } from "../icons";
import { KpiFormattingProvider, KpiDate, useKpiFormatting } from "../SpaceKpisPage/formatting";
import { KpiSparkline } from "../SpaceKpisPage/KpiSparkline";
import { fromIsoDate } from "../SpaceKpisPage/utils";
import type { KpiPinChange } from "./kpiPins";
import { Menu, MenuLinkItem } from "../Menu";
import { PinManager } from "./PinManager";

export interface WorkMapKpiStrip {
  pins: WorkMapKpi[];
  latestKpis: WorkMapKpi[];
  limit: number;
  loading: boolean;
  error: boolean;
  retry: () => void;
  allPath?: string;
  createSpaces: { id: string; name: string; path: string }[];
  detailPath: (kpi: WorkMapKpi) => string;
  search: (input: { query: string; offset: number } | null) => void;
  results: WorkMapKpi[];
  searching: boolean;
  searchError: boolean;
  retrySearch: () => void;
  hasMore: boolean;
  save?: (change: KpiPinChange) => void;
}

export function KpiStrip({
  data,
  spaceName,
  preferences,
}: {
  data: WorkMapKpiStrip;
  spaceName?: string;
  preferences: FormattedTimePreferences;
}) {
  const { t } = useTranslation();
  const displayedKpis = [...data.pins, ...data.latestKpis];
  const [panel, setPanel] = React.useState<"manage" | "browse" | null>(null);
  const close = React.useCallback(() => setPanel(null), []);
  const title = (
    <>
      <IconChartLine size={16} className="text-callout-success-content" />
      {t("KPIs")}
    </>
  );
  const empty = !data.error && !data.loading && displayedKpis.length === 0;
  const labelClass = empty
    ? "inline-flex items-center gap-[7px] font-semibold !text-content-base underline"
    : "inline-flex items-center gap-2 text-sm font-semibold text-link-base underline";
  const actionClass = "ml-auto inline-flex shrink-0 items-center gap-2 px-2 py-1 text-sm font-medium";

  return (
    <KpiFormattingProvider value={preferences}>
      <section
        aria-label={t("KPIs")}
        className={`flex flex-wrap items-center border-b border-surface-outline bg-surface-dimmed px-4 sm:px-7 dark:bg-[#212329] ${empty ? "min-h-10 gap-x-3.5 gap-y-1 py-1 text-[13px] leading-[18px]" : "gap-y-2 py-3 sm:min-h-[60px] sm:flex-nowrap sm:py-2"}`}
      >
        <div
          className={
            empty
              ? "flex items-center gap-3.5 after:h-4 after:border-r after:border-surface-outline"
              : "shrink-0 border-r border-surface-outline pr-5 sm:min-w-[102px]"
          }
        >
          {data.allPath ? (
            <Link to={data.allPath} className={labelClass}>
              {title}
            </Link>
          ) : (
            <UnstyledButton onClick={() => setPanel("browse")} className={labelClass}>
              {title}
            </UnstyledButton>
          )}
          {!empty && (
            <div className="text-xs text-content-dimmed">
              {spaceName ? t("{{name}} space", { name: spaceName }) : t("Across spaces")}
            </div>
          )}
        </div>

        {data.error ? (
          <div role="alert" className="px-4 text-sm">
            {t("Couldn’t load KPIs")}{" "}
            <UnstyledButton className="text-link-base underline" onClick={data.retry}>
              {t("Try again")}
            </UnstyledButton>
          </div>
        ) : data.loading ? (
          <span role="status" className="px-4 text-sm text-content-dimmed">
            {t("Loading…")}
          </span>
        ) : (
          <>
            {displayedKpis.length > 0 ? (
              <div className="order-last flex w-full min-w-0 overflow-x-auto sm:order-none sm:min-h-[73px] sm:w-auto sm:flex-1 sm:items-center">
                {displayedKpis.map((kpi) => (
                  <KpiSummary key={kpi.id} kpi={kpi} href={data.detailPath(kpi)} />
                ))}
              </div>
            ) : (
              <>
                <span className="text-content-dimmed">{t("No KPIs yet.")}</span>
                <CreateKpi spaces={data.createSpaces} />
              </>
            )}
            {displayedKpis.length > 0 && data.save && (
              <DimmedActionLink
                testId="manage-work-map-pins"
                onClick={() => setPanel("manage")}
                underline="never"
                className={actionClass}
              >
                {data.pins.length ? t("Manage pins") : t("Pin KPIs")} <IconChevronRight size={15} />
              </DimmedActionLink>
            )}
          </>
        )}
      </section>

      {panel && !data.loading && !data.error && (
        <PinManager
          mode={panel === "manage" && data.save ? "manage" : "browse"}
          onBrowse={() => setPanel("browse")}
          onClose={close}
          data={data}
        />
      )}
    </KpiFormattingProvider>
  );
}

function KpiSummary({ kpi, href }: { kpi: WorkMapKpi; href: string }) {
  const { t } = useTranslation();
  const { formatNumber } = useKpiFormatting();
  return (
    <BlackLink
      testId={`work-map-kpi-${kpi.id}`}
      to={href}
      underline="hover"
      className="flex min-h-12 shrink-0 items-center gap-2 border-r border-surface-outline px-3 first:pl-0 last:border-0 sm:min-h-[61px] sm:gap-2 sm:px-4 sm:first:pl-4"
    >
      <div>
        <div className="max-w-52 truncate text-[13px] font-medium">{kpi.name}</div>
        <div className="text-xs text-content-dimmed">
          {kpi.spaceName}
          {kpi.period && (
            <>
              {" "}
              · <KpiDate time={fromIsoDate(kpi.period)} />
            </>
          )}
        </div>
      </div>
      {kpi.value === null ? (
        <span className="text-xs text-content-dimmed">{t("No data")}</span>
      ) : (
        <>
          <strong className="text-2xl font-semibold tabular-nums">{formatNumber(kpi.value)}</strong>
          <span className="text-xs text-content-dimmed">{kpi.unit}</span>
          <KpiSparkline entries={kpi.recentValues.map((value) => ({ value }))} width={80} height={26} />
        </>
      )}
    </BlackLink>
  );
}

function CreateKpi({ spaces }: { spaces: WorkMapKpiStrip["createSpaces"] }) {
  const { t } = useTranslation();
  const [first] = spaces;
  if (!first) return null;
  const label = t("Create a KPI");
  if (spaces.length === 1)
    return (
      <Link
        to={first.path}
        className="inline-flex min-h-[30px] items-center font-medium dark:text-blue-300"
        underline="hover"
      >
        {label}
      </Link>
    );
  return (
    <Menu
      triggerLabel={label}
      align="start"
      triggerClassName="min-h-[30px] !p-0 !text-[13px] !leading-[18px] !text-link-base dark:!text-blue-300 hover:underline [&>svg]:hidden"
      headerContent={t("Select a space")}
    >
      {spaces.map((space) => (
        <MenuLinkItem key={space.id} to={space.path} testId={`create-kpi-in-${space.id}`}>
          {space.name}
        </MenuLinkItem>
      ))}
    </Menu>
  );
}
