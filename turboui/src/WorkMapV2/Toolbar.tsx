import React from "react";
import { useTranslation } from "react-i18next";
import { UnstyledButton } from "../Button/UnstalyedButton";
import { IconAdjustmentsHorizontal, IconDots, IconGripVertical, IconTable, IconTimeline } from "../icons";
import { Menu, MenuActionItem, MenuSeparator } from "../Menu";
import { ViewToggle } from "../ViewToggle";
import { ColumnChoices } from "./ColumnChoices";
import { FilterMenu } from "./FilterMenu";
import { CheckChoice, ChoiceGroup } from "./MenuChoices";
import type { WorkMapViewState, WorkMapV2Item } from "./filterWorkMap";
import type { tableLayout } from "./tableLayout";
import type { WorkMapSort } from "../ApiTypes";

interface Props {
  view: WorkMapViewState;
  items: WorkMapV2Item[];
  layout: ReturnType<typeof tableLayout>;
  onChange: (view: WorkMapViewState) => void;
  onSort: (sort: WorkMapSort) => void;
  onReset: () => void;
  onOrganize?: () => void;
  organizeDisabled: boolean;
  onSave?: () => void;
  saving?: boolean;
  adjusted: boolean;
  showCompletionDate: boolean;
  scopeName: string;
  spaceId?: string;
}
export function Toolbar({
  view,
  items,
  layout,
  onChange,
  onSort,
  onReset,
  onSave,
  onOrganize,
  organizeDisabled,
  saving,
  adjusted,
  showCompletionDate,
  scopeName,
  spaceId,
}: Props) {
  const { t } = useTranslation();
  const { phone, visibleColumns } = layout;
  const resetButton = adjusted && (
    <UnstyledButton
      className="min-h-8 px-2 text-[13px] font-medium text-link-base dark:text-blue-300 hover:underline"
      onClick={onReset}
      testId="work-map-reset-view"
    >
      {t("Reset view")}
    </UnstyledButton>
  );
  const sorts: Record<WorkMapSort, string> = {
    map_order: t("Map order"),
    name: t("Name"),
    due_date: t("Due date"),
    status: t("Status"),
    progress: t("Progress"),
  };
  return (
    <div
      className={`min-h-[54px] items-center gap-2 border-y border-surface-outline px-4 py-2 sm:px-7 ${phone ? "grid grid-cols-[auto_1fr_auto]" : "flex flex-wrap"}`}
    >
      <ViewToggle
        className="[&>button]:text-[13px] [&>button]:font-medium dark:[&>button[aria-pressed=true]]:bg-gray-700"
        value={view.view}
        ariaLabel={t("Work map view")}
        options={[
          {
            value: "table",
            label: t("Table"),
            icon: !phone && <IconTable size={14} />,
            onSelect: () => onChange({ ...view, view: "table" }),
          },
          {
            value: "timeline",
            testId: "work-map-timeline",
            label: t("Timeline"),
            icon: !phone && <IconTimeline size={14} />,
            onSelect: () => onChange({ ...view, view: "timeline" }),
          },
        ]}
      />
      {!phone && <span aria-hidden className="mx-1 h-5 border-l border-surface-outline" />}
      <FilterMenu
        compact={phone}
        spaceId={spaceId}
        items={items}
        filters={view.filters}
        onChange={(filters) => onChange({ ...view, filters })}
      />
      <div className={phone ? "flex items-center" : "ml-auto flex items-center gap-2"}>
        {!phone && resetButton}
        <Menu
          testId="work-map-display"
          triggerLabel={phone ? undefined : t("Display")}
          ariaLabel={phone ? t("Actions") : undefined}
          triggerIcon={phone ? IconDots : IconAdjustmentsHorizontal}
          triggerClassName={
            phone ? "min-h-10 min-w-10 flex items-center justify-center" : "!rounded-md !text-[13px] !leading-[18px]"
          }
          align="end"
          size="small"
          contentProps={
            phone
              ? undefined
              : {
                  className:
                    "w-[308px] [&>[role=menuitem]]:text-content-base [&>[role=menuitem]]:font-normal [&>[role=menuitem]]:min-h-[35px]",
                }
          }
        >
          {phone && onOrganize && (
            <MenuActionItem
              testId="work-map-organize"
              disabled={organizeDisabled}
              icon={IconGripVertical}
              onClick={onOrganize}
            >
              {t("Organize")}
            </MenuActionItem>
          )}
          <ChoiceGroup label={t("Sort within each goal")} valueLabel={sorts[view.sort]}>
            {(Object.keys(sorts) as WorkMapSort[]).map((sort) => (
              <CheckChoice key={sort} checked={view.sort === sort} label={sorts[sort]} onChange={() => onSort(sort)} />
            ))}
          </ChoiceGroup>
          {view.view === "table" && (
            <ChoiceGroup label={t("Columns")} valueLabel={t("{{count}} shown", { count: visibleColumns.length })}>
              <ColumnChoices
                columns={view.columns}
                layout={layout}
                showCompletionDate={showCompletionDate}
                onChange={(columns) => onChange({ ...view, columns })}
              />
            </ChoiceGroup>
          )}
          <CheckChoice
            label={t("Show KPIs")}
            checked={view.showKpis}
            onChange={() => onChange({ ...view, showKpis: !view.showKpis })}
          />
          {onSave && <MenuSeparator />}
          {onSave && (
            <MenuActionItem testId="work-map-save-default" disabled={saving} onClick={onSave}>
              {t("Set default view for {{name}}", { name: scopeName })}
            </MenuActionItem>
          )}
        </Menu>
        {!phone && onOrganize && (
          <UnstyledButton
            testId="work-map-organize"
            disabled={organizeDisabled}
            className="flex min-h-8 items-center gap-1.5 rounded px-1.5 text-[13px] font-medium text-content-dimmed hover:bg-surface-highlight hover:text-content-base disabled:opacity-50 disabled:cursor-default"
            onClick={onOrganize}
          >
            <IconGripVertical size={14} />
            {t("Organize")}
          </UnstyledButton>
        )}
      </div>
      {phone && resetButton && <div className="col-span-full justify-self-end">{resetButton}</div>}
    </div>
  );
}
