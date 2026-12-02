import React from "react";
import { DragHandle, DropIndicator, useSortableItem } from "../../../utils/PragmaticDragAndDrop";

import { WorkMap } from "..";

import type { ProjectTemplateSelection } from "../../../ProjectTemplateSelection";
import { SpaceField } from "../../../SpaceField";
import { ChildRows } from "./ChildRows";
import { AssignedDateCell } from "./AssignedDateCell";
import { DueDateCell } from "./DueDateCell";
import { ItemNameCell } from "./ItemNameCell";
import { NextStepCell } from "./NextStepCell";
import { OwnerCell } from "./OwnerCell";
import { ProjectCell } from "./ProjectCell";
import { ProgressCell } from "./ProgressCell";
import { RowContainer } from "./RowContainer";
import { SpaceCell } from "./SpaceCell";
import { Checkbox } from "../../../Checkbox";
import { useTranslation } from "react-i18next";
import { translationText } from "../../../i18n";
import { StatusCell, useTaskStatusEditor } from "./StatusCell";
import { RoleCell } from "./RoleCell";
import type { FormattedTimePreferences } from "../../../FormattedTime";

export type IsItemExpandedFn = (id: string) => boolean;
export type SetItemExpandedFn = (id: string, value: boolean | ((prev: boolean) => boolean)) => void;

interface Props {
  reorder?: {
    index: number;
    disabled: boolean;
  };
  item: WorkMap.Item;
  onTaskStatusChange?: WorkMap.TaskStatusChangeFn;
  level: number;
  isLast: boolean;
  tab: WorkMap.Filter;
  showIndentation: boolean;
  columnOptions?: WorkMap.ColumnOptions;
  addItem?: WorkMap.AddNewItemFn;
  addingEnabled?: boolean;
  spaceSearch?: SpaceField.SearchSpaceFn;
  hideCompanyAccessInQuickAdd?: boolean;
  isExpanded: IsItemExpandedFn;
  setItemExpanded: SetItemExpandedFn;
  profileUser?: WorkMap.Person;
  formattedTimePreferences: FormattedTimePreferences;
  projectTemplates?: ProjectTemplateSelection.Template[];
  onCreateProjectTemplate?: (spaceId: string) => void;
}

export function TableRow(props: Props) {
  const { item, tab, level, columnOptions, isExpanded: getItemExpanded, setItemExpanded } = props;
  const reorder = level === 0 ? props.reorder : undefined;
  const { ref, dragHandleRef, isDragging, closestEdge } = useSortableItem<HTMLTableRowElement>({
    itemId: item.id,
    index: reorder?.index ?? 0,
    scope: "personal-tasks",
    disabled: !reorder || reorder.disabled,
  });
  const { t } = useTranslation();
  const editor = useTaskStatusEditor(item, props.onTaskStatusChange);
  const expanded = getItemExpanded(item.id);

  const handleSetExpanded = React.useCallback<React.Dispatch<React.SetStateAction<boolean>>>(
    (valueOrUpdater) => {
      setItemExpanded(item.id, valueOrUpdater);
    },
    [item.id, setItemExpanded],
  );

  const completeTask = async () => {
    if (!editor.done) return;
    const row = ref.current;
    const hadFocus = row?.contains(document.activeElement);
    const adjacentRow = row?.nextElementSibling ?? row?.previousElementSibling;
    const nextFocus =
      adjacentRow?.querySelector<HTMLElement>("a[href]") ?? row?.closest<HTMLElement>('[tabindex="-1"]');
    const saved = await editor.changeStatus(editor.done);
    if (saved && hadFocus && (document.activeElement === document.body || row?.contains(document.activeElement))) {
      nextFocus?.focus();
    }
  };

  const dueDateCell = (
    <DueDateCell
      tab={tab}
      completedOn={item.completedOn}
      timeframe={item.timeframe}
      status={item.status}
      hide={columnOptions?.hideDueDate}
      formattedTimePreferences={props.formattedTimePreferences}
    />
  );

  return (
    <>
      <RowContainer item={item} sortableRef={ref} isDragging={isDragging}>
        <ItemNameCell
          formattedTimePreferences={props.formattedTimePreferences}
          taskCheckbox={
            columnOptions?.personalTaskLayout && editor.canEdit && editor.done && editor.displayedStatus ? (
              <Checkbox
                size="sm"
                className="relative mx-[14px] max-lg:z-10 lg:mx-1.5 !border-content-subtle before:absolute max-lg:before:size-[44px] max-lg:before:left-1/2 max-lg:before:top-1/2 max-lg:before:-translate-x-1/2 max-lg:before:-translate-y-1/2 lg:before:-inset-x-1.5 lg:before:-inset-y-3 focus-visible:outline-brand-1"
                label={translationText(t("Mark {{task}} as done", { task: item.name }))}
                checked={Boolean(editor.displayedStatus.closed && editor.displayedStatus.color === "green")}
                disabled={editor.saving || editor.displayedStatus.closed}
                onChange={completeTask}
              />
            ) : undefined
          }
          reorderControls={
            reorder && (
              <div className="flex items-center sm:mr-1">
                <span
                  ref={dragHandleRef as React.RefObject<HTMLSpanElement>}
                  className="inline-flex w-4 shrink-0 max-lg:relative max-lg:z-10"
                  data-test-id={`drag-task-${item.id}`}
                >
                  <DragHandle isDragging={isDragging} disabled={reorder.disabled} className="opacity-100" />
                </span>
                {closestEdge && <DropIndicator edge={closestEdge} />}
              </div>
            )
          }
          item={item}
          level={level}
          expanded={expanded}
          setExpanded={handleSetExpanded}
          showIndentation={props.showIndentation}
          showTaskContext={columnOptions?.personalTaskLayout}
          addingEnabled={props.addingEnabled && tab !== "completed"}
          spaceSearch={props.spaceSearch}
          addItem={props.addItem}
          hideCompanyAccess={props.hideCompanyAccessInQuickAdd}
          projectTemplates={props.projectTemplates}
          onCreateProjectTemplate={props.onCreateProjectTemplate}
        />
        {columnOptions?.personalTaskLayout && dueDateCell}
        <StatusCell
          hideOnMobile={columnOptions?.personalTaskLayout}
          item={item}
          hide={columnOptions?.hideStatus}
          editor={editor}
        />
        <ProgressCell item={item} hide={tab === "completed" || columnOptions?.hideProgress} />
        {!columnOptions?.personalTaskLayout && dueDateCell}
        <AssignedDateCell
          assignedAt={item.assignedAt}
          hide={columnOptions?.hideAssignedDate}
          formattedTimePreferences={props.formattedTimePreferences}
        />
        <SpaceCell item={item} hide={columnOptions?.hideSpace} />
        <ProjectCell item={item} hide={columnOptions?.hideProject} />
        <OwnerCell item={item} hide={columnOptions?.hideOwner} />
        {props.profileUser && <RoleCell item={item} hide={columnOptions?.hideRole} profileUser={props.profileUser} />}
        <NextStepCell
          nextStep={item.nextStep}
          status={item.status}
          hide={tab === "completed" || columnOptions?.hideNextStep}
        />
      </RowContainer>

      <ChildRows {...props} expanded={expanded} isExpanded={getItemExpanded} setItemExpanded={setItemExpanded} />
    </>
  );
}
