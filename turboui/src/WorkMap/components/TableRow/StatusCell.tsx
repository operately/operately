import React from "react";
import classNames from "../../../utils/classnames";
import { StatusBadge } from "../../../StatusBadge";
import { WorkMap } from "..";
import { StatusSelector } from "../../../StatusSelector";
import { findCompletedStatus } from "../../../TaskBoard/utils/status";
import { showErrorToast, showSuccessToast } from "../../../Toasts";
import { useTranslation } from "react-i18next";

export function useTaskStatusEditor(item: WorkMap.Item, onTaskStatusChange?: WorkMap.TaskStatusChangeFn) {
  const { t } = useTranslation();
  const [saving, setSaving] = React.useState(false);
  const [optimisticStatus, setOptimisticStatus] = React.useState<StatusSelector.StatusOption>();
  const displayedStatus = optimisticStatus ?? item.taskStatus;

  React.useEffect(() => {
    setOptimisticStatus(undefined);
  }, [item.taskStatus?.id]);

  const canEdit = Boolean(item.type === "task" && item.canEditTask && onTaskStatusChange && item.taskStatuses?.length);
  const available = item.taskStatuses?.filter((status) => !status.legacy) ?? [];
  // Older tasks can carry the original default status with a different ID from the board's.
  const restorableStatus =
    available.find((status) => status.id === displayedStatus?.id) ??
    available.find(
      (status) =>
        displayedStatus &&
        status.value === displayedStatus.value &&
        status.label === displayedStatus.label &&
        status.color === displayedStatus.color &&
        status.closed === displayedStatus.closed,
    );
  const done = restorableStatus && findCompletedStatus(available.filter((status) => status.closed));

  const changeStatus = async (status: StatusSelector.StatusOption) => {
    if (!canEdit || !onTaskStatusChange || saving || status.id === displayedStatus?.id) return false;

    const previous = displayedStatus;
    setOptimisticStatus(status);
    setSaving(true);
    try {
      await onTaskStatusChange(item, status);
      if (restorableStatus && !restorableStatus.closed && status.closed && status.color === "green") {
        showSuccessToast(t("Completed"), item.name, {
          duration: 10000,
          action: {
            label: t("Undo"),
            onClick: async () => {
              try {
                await onTaskStatusChange(item, restorableStatus);
                setOptimisticStatus(restorableStatus);
              } catch {
                showErrorToast(t("Error"), t("Failed to update task status."));
              }
            },
          },
        });
      }
      return true;
    } catch {
      setOptimisticStatus(previous ?? undefined);
      showErrorToast(t("Error"), t("Failed to update task status."));
      return false;
    } finally {
      setSaving(false);
    }
  };

  return { canEdit, displayedStatus, saving, changeStatus, done };
}

interface Props {
  item: WorkMap.Item;
  hide?: boolean;
  hideOnMobile?: boolean;
  editor: ReturnType<typeof useTaskStatusEditor>;
}

export function StatusCell({ item, hide, editor, hideOnMobile }: Props) {
  const { t } = useTranslation();
  if (hide) return null;
  const { canEdit, displayedStatus, saving, changeStatus } = editor;
  const status = item.taskStatus ?? item.status;
  const customLabel = item.type !== "task" && status === "pending" ? t("Check-in pending") : undefined;

  return (
    <td className={classNames("py-2 px-2 md:px-4", hideOnMobile && "hidden lg:table-cell")}>
      {canEdit ? (
        <StatusSelector
          status={displayedStatus}
          statusOptions={item.taskStatuses ?? []}
          onChange={changeStatus}
          readonly={saving}
          showFullBadge
          size="sm"
          testId={`task-status-${item.id}`}
        />
      ) : (
        <StatusBadge status={status} customLabel={customLabel} />
      )}
    </td>
  );
}
