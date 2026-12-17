import { useTranslation } from "react-i18next";
import React from "react";

import { Modal } from "../../Modal";
import { PrimaryButton, SecondaryButton } from "../../Button";
import { IconPlus } from "../../icons";
import { StatusSelector } from "../../StatusSelector";
import { StatusAppearancePicker } from "../../StatusCustomization/StatusAppearancePicker";
import { generateId, generateStatusValueFromLabel, getStatusAppearance } from "../../StatusCustomization/utils";
import { createTestId } from "../../TestableElement";

interface Props {
  isOpen: boolean;
  onClose: () => void;
  existingStatuses: StatusSelector.StatusOption[];
  statusToEdit?: StatusSelector.StatusOption;
  onStatusCreated: (status: StatusSelector.StatusOption) => void;
  onStatusUpdated: (status: StatusSelector.StatusOption) => void;
}

export function AddStatusModal({
  isOpen,
  onClose,
  existingStatuses,
  statusToEdit,
  onStatusCreated,
  onStatusUpdated,
}: Props) {
  const { t } = useTranslation();
  const [label, setLabel] = React.useState("");
  const [appearance, setAppearance] = React.useState(() => getStatusAppearance(statusToEdit));

  React.useEffect(() => {
    if (isOpen) {
      setLabel(statusToEdit?.label ?? "");
      setAppearance(getStatusAppearance(statusToEdit));
    }
  }, [isOpen, statusToEdit]);

  const handleSubmit = React.useCallback(
    (event: React.FormEvent) => {
      event.preventDefault();

      const trimmedLabel = label.trim();
      if (!trimmedLabel) return;

      if (statusToEdit) {
        // Keep the value stable because it identifies the Kanban column.
        onStatusUpdated({ ...statusToEdit, ...appearance, label: trimmedLabel });
      } else {
        const valueBase = generateStatusValueFromLabel(trimmedLabel);
        const existingValues = new Set(existingStatuses.map((status) => status.value));
        let value = valueBase;
        let suffix = 1;

        while (existingValues.has(value)) {
          value = `${valueBase}_${suffix++}`;
        }

        onStatusCreated({
          id: generateId(),
          label: trimmedLabel,
          value,
          ...appearance,
          index: (existingStatuses.at(-1)?.index ?? existingStatuses.length - 1) + 1,
        });
      }
      onClose();
    },
    [appearance, existingStatuses, label, onClose, onStatusCreated, onStatusUpdated, statusToEdit],
  );

  const isEditing = Boolean(statusToEdit);

  return (
    <Modal
      isOpen={isOpen}
      onClose={onClose}
      title={isEditing ? t("Edit status") : t("Add status")}
      size="small"
      testId={createTestId("status-modal", isEditing ? "edit" : "add")}
    >
      <form onSubmit={handleSubmit} className="space-y-4">
        <div className="space-y-2">
          <label className="block text-sm font-medium text-content-base">{t("Name")}</label>
          <div className="flex items-center gap-2">
            <StatusAppearancePicker value={appearance} onChange={setAppearance} testId={"status-appearance-trigger"} />
            <div className="flex-1 flex items-center gap-2 rounded-lg border border-surface-outline bg-surface-base px-3 py-1.5">
              <input
                type="text"
                value={label}
                onChange={(event) => setLabel(event.target.value)}
                placeholder={t("Status name")}
                className="flex-1 bg-transparent border-none outline-none text-sm text-content-base placeholder:text-content-dimmed"
                data-test-id={"status-name-input"}
              />
            </div>
          </div>
        </div>

        <div className="flex justify-end gap-3 pt-2">
          <SecondaryButton type="button" onClick={onClose} testId={"status-cancel"}>
            {t("Cancel")}
          </SecondaryButton>
          <PrimaryButton
            type="submit"
            icon={!isEditing && IconPlus}
            disabled={label.trim().length === 0}
            testId={"status-save"}
          >
            {isEditing ? t("Save changes") : t("Add status")}
          </PrimaryButton>
        </div>
      </form>
    </Modal>
  );
}
