import React from "react";
import { useTranslation } from "react-i18next";
import type { WorkMapColumn } from "../ApiTypes";
import { MenuActionItem } from "../Menu";
import { mapColumns } from "./filterWorkMap";
import { CheckChoice } from "./MenuChoices";
import { columnLabels } from "./Table";
import type { tableLayout } from "./tableLayout";

interface Props {
  columns: WorkMapColumn[];
  layout: ReturnType<typeof tableLayout>;
  showCompletionDate: boolean;
  onChange: (columns: WorkMapColumn[]) => void;
}

export function ColumnChoices({ columns, layout, showCompletionDate, onChange }: Props) {
  const { t } = useTranslation();
  const labels = columnLabels(t, showCompletionDate);
  const [expandedColumn, setExpandedColumn] = React.useState<WorkMapColumn>();
  const { visibleColumns, showColumn } = layout;

  return mapColumns.map((column) => {
    const label = labels[column];
    const isSelected = columns.includes(column);
    const isVisible = visibleColumns.includes(column);
    const added = isVisible ? undefined : showColumn(column);
    const needsRoom = !isVisible && !added;
    const expanded = needsRoom ? expandedColumn === column : undefined;
    const replacements = expanded
      ? visibleColumns.flatMap((visible) => {
          const selected = visible === "name" ? undefined : showColumn(column, visible);
          return selected ? [{ visible, selected }] : [];
        })
      : [];

    function removeColumn() {
      onChange(columns.filter((c) => c !== column));
    }

    function selectColumn() {
      if (isVisible) removeColumn();
      else if (added) onChange(added);
      else setExpandedColumn(expanded ? undefined : column);
    }

    return (
      <React.Fragment key={column}>
        <CheckChoice
          label={
            isSelected && needsRoom ? (
              <span>
                {label}
                <span className="sr-only">{t("Hidden at this width")}</span>
              </span>
            ) : (
              label
            )
          }
          checked={isVisible}
          expanded={expanded}
          onChange={column === "name" ? undefined : selectColumn}
        />
        {expanded && (
          <div className="ml-3 border-l border-surface-outline pl-2">
            {replacements.map(({ visible, selected }) => (
              <MenuActionItem key={visible} className="rounded" onClick={() => onChange(selected)}>
                {t("Replace {{column}}", { column: labels[visible] })}
              </MenuActionItem>
            ))}
            {replacements.length === 0 && (
              <p className="px-3 py-1 text-xs text-content-subtle">{t("Hide more columns to make room.")}</p>
            )}
            {isSelected && (
              <MenuActionItem className="rounded" onClick={removeColumn}>
                {t("Remove from selection")}
              </MenuActionItem>
            )}
          </div>
        )}
      </React.Fragment>
    );
  });
}
