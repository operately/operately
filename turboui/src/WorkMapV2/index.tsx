import React from "react";
import { useTranslation } from "react-i18next";
import type { WorkMapFilter, WorkMapSort } from "../ApiTypes";
import { SecondaryButton } from "../Button";
import type { FormattedTimePreferences } from "../FormattedTime";
import { tn } from "../i18n";
import { IconChevronRight } from "../icons";
import { BlackLink } from "../Link";
import { PageNew } from "../Page";
import { useStateWithLocalStorage } from "../utils/useStateWithLocalStorage";
import {
  filterWorkMap,
  referenceId,
  updateCollapsed,
  visibleRows,
  type WorkMapViewState,
  type WorkMapV2Item,
} from "./filterWorkMap";
import { EmptyWork } from "./EmptyWork";
import { Timeline } from "./Timeline";
import { KpiStrip, type WorkMapKpiStrip } from "./KpiStrip";
import { Table } from "./Table";
import { Organize, type Organization } from "./Organize";
import { showsFilteredWork } from "./organization";
import { useAddWork, type WorkMapCreation } from "./AddWork";
import { Toolbar } from "./Toolbar";
import type { ItemEditing } from "./ItemFields";
import { tableLayout } from "./tableLayout";
import { useElementWidth } from "./useElementWidth";

export { builtInWorkMapView, mapColumns, type WorkMapViewState, type WorkMapV2Item } from "./filterWorkMap";

export interface WorkMapV2PageProps {
  title: string;
  viewerId: string;
  space?: { id: string; name: string; href: string };
  organization?: Organization;
  creation?: WorkMapCreation;
  kpis?: WorkMapKpiStrip;
  itemEditing?: ItemEditing;
  items: WorkMapV2Item[];
  view: WorkMapViewState;
  defaultFilters: WorkMapFilter[];
  onViewChange: (view: WorkMapViewState) => void;
  onReset: () => void;
  adjusted: boolean;
  scopeName: string;
  orderedItemIds?: string[];
  onSaveDefault?: () => void;
  saving?: boolean;
  formattedTimePreferences: FormattedTimePreferences;
}

export function WorkMapV2Page({
  title,
  viewerId,
  organization,
  creation,
  kpis,
  itemEditing,
  space,
  items,
  view,
  defaultFilters,
  onViewChange,
  onReset,
  adjusted,
  scopeName,
  orderedItemIds,
  onSaveDefault,
  saving,
  formattedTimePreferences,
}: WorkMapV2PageProps) {
  const { t } = useTranslation();
  const [collapsed, setCollapsed] = useStateWithLocalStorage<Set<string>>(
    "workmap-v2:collapsed",
    `${referenceId(viewerId)}:${space ? referenceId(space.id) : "company"}`,
    new Set(),
    {
      serialize: (ids) => JSON.stringify([...ids]),
      deserialize: (value) => new Set(JSON.parse(value)),
    },
  );
  const addWork = useAddWork(creation, scopeName, space?.id, (id) => {
    setCollapsed((previous) => updateCollapsed(previous, id, "expand"));
  });
  const [organizing, setOrganizing] = React.useState(false);
  const { locale, timezone } = formattedTimePreferences;
  const { rows, counts, hasPending, undated } = React.useMemo(
    () => filterWorkMap(items, view, orderedItemIds ?? [], locale, timezone, space?.id),
    [items, view, orderedItemIds, locale, timezone, space?.id],
  );
  const organizeRows = organizing
    ? filterWorkMap(
        items,
        { ...view, sort: "map_order", filters: [] },
        orderedItemIds ?? [],
        locale,
        timezone,
        space?.id,
      ).rows
    : [];
  const visible = React.useMemo(() => visibleRows(rows, collapsed), [rows, collapsed]);
  const header = React.useRef<HTMLElement>(null);
  const width = useElementWidth(header, 1280);

  function changeSort(sort: WorkMapSort, reverseSort = sort === view.sort && view.reverseSort) {
    onViewChange({ ...view, sort, reverseSort });
  }

  function clearFilters() {
    const defaults = { ...view, filters: defaultFilters };
    const defaultsMatch =
      filterWorkMap(items, defaults, orderedItemIds ?? [], locale, timezone, space?.id).rows.length > 0;
    onViewChange(defaultsMatch ? defaults : { ...view, filters: [] });
  }

  function toggle(id: string) {
    setCollapsed((previous) => updateCollapsed(previous, id, "toggle"));
  }
  const typeFilter = view.filters.find((f) => f.field === "work_type" && f.operator !== "is_not");
  const onlyType = typeFilter?.values.length === 1 ? typeFilter.values[0] : undefined;
  const showCompletionDate = view.filters.some(
    ({ field, operator, values }) =>
      field === "lifecycle" &&
      (operator === "is_not"
        ? values.includes("active") && values.includes("paused") && !values.includes("closed")
        : values.length === 1 && values[0] === "closed"),
  );
  const layout = tableLayout(width, view.columns, visible, showCompletionDate);
  function summary() {
    if (space && counts.goal === 0)
      return tn("1 project in {{space}}", "{{count}} projects in {{space}}", counts.project, { space: space.name });
    if (onlyType === "project") return tn("1 matching project", "{{count}} matching projects", counts.project);
    if (onlyType === "goal") return tn("1 matching goal", "{{count}} matching goals", counts.goal);
    return [tn("1 goal", "{{count}} goals", counts.goal), tn("1 project", "{{count}} projects", counts.project)].join(
      " · ",
    );
  }

  return (
    <PageNew title={title} size="fullwidth" className="dark:bg-[#202126] dark:text-[#f0f0f3]">
      <header ref={header} className="flex min-h-[62px] items-center justify-between gap-4 px-4 sm:px-7">
        <div className="flex min-w-0 items-center gap-2.5">
          {space && (
            <>
              <BlackLink
                to={space.href}
                underline="hover"
                className="truncate text-[17px] font-medium leading-6 !text-content-dimmed dark:!text-[#c2c4cd]"
              >
                {space.name}
              </BlackLink>
              <IconChevronRight size={16} className="shrink-0 text-content-dimmed" />
            </>
          )}
          <h1 className="min-w-0 break-words text-[22px] font-semibold leading-tight tracking-[-0.5px] sm:leading-[31px]">
            {space ? t("Work Map") : title}
          </h1>
        </div>
        {items.length > 0 && !organizing && addWork.menu}
      </header>

      {organizing && organization ? (
        <Organize
          initialRows={organizeRows}
          filtersPaused={showsFilteredWork(rows, organizeRows)}
          columns={view.columns}
          width={width}
          formattedTimePreferences={formattedTimePreferences}
          organization={organization}
          onClose={() => setOrganizing(false)}
        />
      ) : (
        <>
          {items.length > 0 && (
            <Toolbar
              items={items}
              layout={layout}
              showCompletionDate={showCompletionDate}
              view={view}
              onChange={onViewChange}
              onSort={changeSort}
              onReset={onReset}
              adjusted={adjusted}
              scopeName={scopeName}
              spaceId={space?.id}
              organizeDisabled={hasPending}
              onOrganize={organization ? () => setOrganizing(true) : undefined}
              onSave={onSaveDefault}
              saving={saving}
            />
          )}
          {view.showKpis && kpis && (
            <KpiStrip data={kpis} spaceName={space?.name} preferences={formattedTimePreferences} />
          )}
          {!items.length ? (
            addWork.onboarding || <EmptyWork onAddProject={addWork.addProject} onAddGoal={addWork.addGoal} />
          ) : rows.length > 0 ? (
            <>
              {view.view === "table" ? (
                <Table
                  itemEditing={itemEditing}
                  quickAdd={addWork.quickAdd}
                  rows={visible}
                  showCompletionDate={showCompletionDate}
                  layout={layout}
                  sorting={{
                    sort: view.sort,
                    reverseSort: view.reverseSort,
                    onSort: (sort) => changeSort(sort, sort === view.sort && !view.reverseSort),
                  }}
                  onToggle={toggle}
                  formattedTimePreferences={formattedTimePreferences}
                />
              ) : (
                <Timeline
                  rows={visible}
                  onToggle={toggle}
                  scale={view.timelineScale}
                  onScale={(timelineScale) => onViewChange({ ...view, timelineScale })}
                  preferences={formattedTimePreferences}
                />
              )}
              <footer
                role="status"
                className="flex flex-wrap justify-between gap-2 px-4 py-4 text-xs text-content-dimmed sm:px-7"
              >
                {summary()}
                {view.view === "timeline" && (
                  <span>
                    {[
                      undated.goal > 0 && tn("1 goal without dates", "{{count}} goals without dates", undated.goal),
                      undated.project > 0 &&
                        tn("1 project without dates", "{{count}} projects without dates", undated.project),
                    ]
                      .filter(Boolean)
                      .join(" · ")}
                  </span>
                )}
              </footer>
            </>
          ) : (
            <div className="flex flex-col items-center gap-2 px-4 py-16 text-center sm:pt-[100px]">
              <h2 className="text-[23px] font-semibold leading-8">
                {onlyType === "project" ? t("No projects match these filters") : t("No matching work.")}
              </h2>
              <p className="text-sm text-content-dimmed">{t("Try another filter or clear them to see more work.")}</p>
              <SecondaryButton className="mt-2" size="sm" onClick={clearFilters}>
                {t("Clear filters")}
              </SecondaryButton>
            </div>
          )}
        </>
      )}
      {addWork.dialogs}
    </PageNew>
  );
}

export { applyKpiPinChange, type KpiPinChange } from "./kpiPins";
