import React from "react";
import { useTranslation } from "react-i18next";
import { PrimaryButton, SecondaryButton } from "../Button";
import { CompanyKpiTable, CompanyKpiPinnedCount, type CompanyKpiTableProps } from "../CompanyKpiTable";
import { Dropdown } from "../FormElements/Dropdown";
import { Textfield } from "../FormElements/Textfield";
import { Menu, MenuLinkItem } from "../Menu";
import { PageNew } from "../Page";
import { BlackLink } from "../Link";
import { IconChevronLeft, IconPlus } from "../icons";

type Option = { id: string; name: string };

interface Props extends Pick<CompanyKpiTableProps, "formattedTimePreferences" | "kpiPath" | "goalPath" | "pinning"> {
  workMapPath: string;
  spaces: Option[];
  goals: Option[];
  onOpenGoals: () => void;
  retryOptions?: () => void;
  retryPins?: () => void;
  createSpaces: (Option & { path: string })[];
  query: string;
  space: string;
  goal: string;
  onQueryChange: (value: string) => void;
  onSpaceChange: (id: string) => void;
  onGoalChange: (id: string) => void;
  onClear: () => void;
  page: number;
  lastPage: number;
  onPageChange: (page: number) => void;
  results?: Pick<CompanyKpiTableProps, "kpis" | "totalCount" | "pinnedCount" | "spaceCount">;
  loading: boolean;
  error: boolean;
  retry: () => void;
}

export function CompanyKpisPage(props: Props) {
  const { t } = useTranslation();
  const title = t("Company KPIs");
  const filtered = Boolean(props.query || props.space || props.goal);
  const { results } = props;

  return (
    <PageNew title={title} size="fullwidth" testId="company-kpis">
      <div className="min-w-0 space-y-4 p-4 sm:p-6">
        <header className="flex flex-col gap-1">
          <BlackLink
            to={props.workMapPath}
            underline="hover"
            className="inline-flex self-start items-center gap-1 text-xs text-content-dimmed"
          >
            <IconChevronLeft size={12} />
            {t("Work Map")}
          </BlackLink>
          <div className="flex items-center justify-between gap-3">
            <h1 className="text-2xl font-semibold">{title}</h1>
            {props.createSpaces.length === 1 && (
              <PrimaryButton size="sm" icon={IconPlus} linkTo={props.createSpaces[0]?.path} testId="new-company-kpi">
                {t("New KPI")}
              </PrimaryButton>
            )}
            {props.createSpaces.length > 1 && (
              <Menu
                triggerIcon={IconPlus}
                triggerLabel={t("New KPI")}
                testId="new-company-kpi"
                align="end"
                triggerClassName="rounded bg-brand-1 px-3 py-1.5 text-white-1"
                headerContent={t("Select a space")}
              >
                {props.createSpaces.map((s) => (
                  <MenuLinkItem key={s.id} to={s.path} testId={`create-kpi-in-${s.id}`}>
                    {s.name}
                  </MenuLinkItem>
                ))}
              </Menu>
            )}
          </div>
        </header>
        <div className="flex flex-wrap items-center gap-2">
          <Textfield
            type="search"
            className="min-w-0 w-full sm:w-60"
            inputClassName="min-w-0 text-sm"
            testId="company-kpi-search"
            aria-label={t("Search KPIs")}
            placeholder={t("Search KPIs")}
            value={props.query}
            onChange={(e) => props.onQueryChange(e.target.value)}
          />
          <Dropdown
            testId="company-kpi-space"
            items={[{ id: "", name: t("All spaces") }, ...props.spaces]}
            value={props.space}
            onSelect={(s) => props.onSpaceChange(s.id)}
          />
          <Dropdown
            testId="company-kpi-goal"
            onOpen={props.onOpenGoals}
            items={[
              { id: "all", name: t("All KPIs") },
              { id: "with", name: t("With active goals") },
              { id: "without", name: t("Without active goals") },
              ...props.goals,
            ]}
            value={props.goal}
            placeholder={t("Active goals")}
            onSelect={(g) => props.onGoalChange(g.id === "all" ? "" : g.id)}
          />
          {filtered && (
            <SecondaryButton size="xs" testId="clear-kpi-filters" onClick={props.onClear}>
              {t("Clear filters")}
            </SecondaryButton>
          )}
          {results && !props.error && !props.loading && (
            <div className="ml-auto">
              <CompanyKpiPinnedCount count={results.pinnedCount} locale={props.formattedTimePreferences.locale} />
            </div>
          )}
        </div>
        {props.retryOptions && <LoadError message={t("Couldn’t load filter options.")} retry={props.retryOptions} />}
        {props.retryPins && <LoadError message={t("Couldn’t load KPI pin settings.")} retry={props.retryPins} />}
        {props.error ? (
          <LoadError message={t("Couldn’t load KPIs")} retry={props.retry} />
        ) : props.loading ? (
          <div role="status">{t("Loading…")}</div>
        ) : (
          results && (
            <CompanyKpiTable
              {...results}
              workMapV2Enabled
              showPinnedCount={false}
              pinning={props.pinning}
              emptyMessage={
                filtered ? undefined : t("No KPIs yet. Track a number over time, like weekly active teams.")
              }
              formattedTimePreferences={props.formattedTimePreferences}
              kpiPath={props.kpiPath}
              goalPath={props.goalPath}
            />
          )
        )}
        {results && !props.loading && !props.error && props.lastPage > 1 && (
          <div className="flex justify-end gap-2">
            <SecondaryButton size="xs" disabled={props.page <= 1} onClick={() => props.onPageChange(props.page - 1)}>
              {t("Previous")}
            </SecondaryButton>
            <SecondaryButton
              size="xs"
              disabled={props.page >= props.lastPage}
              onClick={() => props.onPageChange(props.page + 1)}
            >
              {t("Next")}
            </SecondaryButton>
          </div>
        )}
      </div>
    </PageNew>
  );
}

function LoadError({ message, retry }: { message: string; retry: () => void }) {
  const { t } = useTranslation();
  return (
    <div role="alert" className="flex items-center gap-2 text-sm">
      {message}
      <SecondaryButton size="xs" onClick={retry}>
        {t("Try again")}
      </SecondaryButton>
    </div>
  );
}
