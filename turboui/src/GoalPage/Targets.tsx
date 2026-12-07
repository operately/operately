import { useTranslation } from "react-i18next";
import * as React from "react";

import { GoalPage } from ".";
import { SecondaryButton } from "../Button";
import { GoalTargetList } from "../GoalTargetList";
import { KpiTargetForm } from "./KpiTargetForm";
import { KpiTargetPicker } from "./KpiTargetPicker";
import { SectionHeader } from "./SectionHeader";
import { mobileActionClassName } from "./mobileActionClassName";

export function Targets(props: GoalPage.State) {
  const { t } = useTranslation();
  const [addActive, setAddActive] = React.useState(false);

  const [createMore, setCreateMore] = React.useState(false);
  const editor = props.kpiTargetEditor;
  const editingKpi = !!editor?.selection;

  return (
    <div>
      <SectionHeader
        title={t("Targets")}
        buttons={
          <>
            <SecondaryButton
              size="xxs"
              onClick={() => setAddActive(true)}
              testId="add-target"
              className={mobileActionClassName}
            >
              {t("Add")}
            </SecondaryButton>
            {editor && <KpiTargetPicker editor={editor} />}
          </>
        }
        showButtons={props.permissions.canEdit && !addActive && !editingKpi}
      />

      {Boolean(!editingKpi && !addActive && props.targets.length === 0) && (
        <div className="mt-1">
          <div className="text-content-dimmed text-sm">
            {props.permissions.canEdit
              ? t("Add targets to track quantitative progress with numbers.")
              : t("The champion hasn't yet set targets for this goal.")}
          </div>
        </div>
      )}

      {editor && editingKpi && (
        <KpiTargetForm
          editor={editor}
          dueDate={props.dueDate}
          locale={props.formattedTimePreferences.locale}
          createMore={createMore}
          setCreateMore={setCreateMore}
        />
      )}
      <div className="mt-3">
        <GoalTargetList
          actionButtonClassName={mobileActionClassName}
          targets={props.targets}
          formattedTimePreferences={props.formattedTimePreferences}
          canReorder={props.permissions.canEdit}
          showEditButton={props.permissions.canEdit}
          showUpdateButton={props.permissions.canEdit}
          onEditKpiTarget={
            editor &&
            ((target) => {
              if (target.kpiId) {
                setAddActive(false);
                editor.open({ id: target.kpiId, name: target.kpiSource?.name ?? target.name }, target);
              }
            })
          }
          addActive={addActive && !editingKpi}
          onAddActiveChange={(active) => setAddActive(active)}
          addTarget={props.addTarget}
          deleteTarget={props.deleteTarget}
          updateTarget={props.updateTarget}
          updateTargetValue={props.updateTargetValue}
          updateTargetIndex={props.updateTargetIndex}
        />
      </div>
    </div>
  );
}
