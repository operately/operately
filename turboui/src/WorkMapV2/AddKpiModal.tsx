import React from "react";
import { useTranslation } from "react-i18next";
import { PrimaryButton, SecondaryButton } from "../Button";
import { SelectBoxControl } from "../Forms/SelectBox";
import Modal from "../Modal";
import { SpaceField } from "../SpaceField";
import { formatCadence } from "../SpaceKpisPage/utils";
import type { SpaceKpisPage } from "../SpaceKpisPage/types";
import { TextField } from "../TextField";
import { showErrorToast } from "../Toasts";
import { IconChevronDown } from "../icons";

export interface NewWorkMapKpi {
  name: string;
  space: SpaceField.Space;
  unit: string;
  cadence: SpaceKpisPage.Cadence;
}

interface AddKpiModalProps {
  space?: SpaceField.Space;
  spaceSearch: SpaceField.SearchSpaceFn;
  save: (kpi: NewWorkMapKpi) => Promise<void>;
  close: () => void;
}

export function AddKpiModal(props: AddKpiModalProps) {
  const { t } = useTranslation();
  const [name, setName] = React.useState("");
  const [space, setSpace] = React.useState<SpaceField.Space | null>(props.space ?? null);
  const [unit, setUnit] = React.useState("");
  const [cadence, setCadence] = React.useState<SpaceKpisPage.Cadence>("monthly");
  const [errors, setErrors] = React.useState<{ name?: string; space?: string; unit?: string }>({});
  const [submitting, setSubmitting] = React.useState(false);

  async function submit() {
    const nextErrors = {
      name: name.trim() ? undefined : t("Cannot be empty"),
      space: space ? undefined : t("Please select a space"),
      unit: unit.trim() ? undefined : t("Cannot be empty"),
    };
    setErrors(nextErrors);
    if (!space || nextErrors.name || nextErrors.unit) return;

    setSubmitting(true);
    try {
      await props.save({ name: name.trim(), space, unit: unit.trim(), cadence });
      props.close();
    } catch (error) {
      console.error("Failed to create KPI:", error);
      showErrorToast(t("Network error"), t("Failed to create the KPI."));
      setSubmitting(false);
    }
  }

  return (
    <Modal isOpen onClose={props.close} size="large" closeOnBackdropClick={false} testId="add-kpi-modal">
      <div className="p-4">
        <h1 className="font-bold text-xl w-52">{t("Add KPI")}</h1>

        <form
          className="mt-6"
          onSubmit={(event) => {
            event.preventDefault();
            void submit();
          }}
        >
          <div className="flex flex-col gap-4">
            <TextField
              autofocus
              label={t("Name")}
              variant="form-field"
              placeholder={t("e.g. Monthly Recurring Revenue")}
              text={name}
              onChange={setName}
              error={errors.name}
              testId="kpi-name"
            />

            <SpaceField
              label={t("Space")}
              space={space}
              setSpace={setSpace}
              search={props.spaceSearch}
              variant="form-field"
              testId="kpi-space"
              error={errors.space}
            />

            <div className="grid grid-cols-2 gap-4">
              <TextField
                label={t("Unit")}
                variant="form-field"
                placeholder={t("e.g. USD, %, users")}
                text={unit}
                onChange={setUnit}
                error={errors.unit}
                testId="kpi-unit"
              />
              <div className="min-w-0">
                <label htmlFor="kpi-cadence" className="font-bold text-sm mb-1 block text-left">
                  {t("Cadence")}
                </label>
                <SelectBoxControl
                  id="kpi-cadence"
                  value={cadence}
                  onChange={(value) => setCadence(value === "weekly" ? "weekly" : "monthly")}
                  options={[
                    { value: "weekly", label: formatCadence("weekly") },
                    { value: "monthly", label: formatCadence("monthly") },
                  ]}
                  searchable={false}
                  components={{
                    DropdownIndicator: () => <IconChevronDown size={16} className="text-content-subtle" />,
                  }}
                  portalMenu
                />
              </div>
            </div>
          </div>

          <div className="flex items-center justify-end mt-8">
            <div className="flex space-x-3">
              <SecondaryButton type="button" testId="cancel" size="sm" onClick={props.close}>
                {t("Cancel")}
              </SecondaryButton>
              <PrimaryButton type="submit" loading={submitting} testId="submit" size="sm">
                {t("Add KPI")}
              </PrimaryButton>
            </div>
          </div>
        </form>
      </div>
    </Modal>
  );
}
