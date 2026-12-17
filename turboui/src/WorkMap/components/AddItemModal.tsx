import { Trans, useTranslation } from "react-i18next";
import React from "react";
import Modal from "../../Modal";

import { PrimaryButton, SecondaryButton } from "../../Button";
import { PrivacyField } from "../../PrivacyField";
import { BlackLink } from "../../Link";
import { ProjectTemplateFields, ProjectTemplateSelection } from "../../ProjectTemplateSelection";
import { SpaceField } from "../../SpaceField";
import { SwitchToggle } from "../../SwitchToggle";
import { TextField } from "../../TextField";
import { dismissToast, showErrorToast } from "../../Toasts";

export namespace AddItemModal {
  export interface SaveProps {
    name: string;
    type: "goal" | "project";
    space: SpaceField.Space;
    parentId: string | null;
    accessLevels: PrivacyField.AccessLevels;
    templateId?: string;
    startDate?: string;
  }

  export interface Props {
    isOpen: boolean;
    close: () => void;
    space?: SpaceField.Space;
    parentGoal: { id: string; name: string } | null;
    spaceSearch: SpaceField.SearchSpaceFn;
    save: (props: SaveProps) => Promise<{ id: string }>;
    templateLibraryPath?: string;
    initialTemplateId?: string;
    getSpacePrivacy?: (spaceId: string) => Promise<boolean>;
    initialItemType?: ItemType;
    hideTypeSelector?: boolean;
    hideCompanyAccess?: boolean;
    hideCreateMore?: boolean;
    keepOpenAfterSave?: boolean;
    optimistic?: ReturnType<typeof useOptimisticCreation>;
    onSaved?: (type: ItemType, id: string) => void | Promise<void>;
    templates?: ProjectTemplateSelection.Template[];
    onCreateProjectTemplate?: (spaceId: string) => void;
  }

  export type ItemType = "goal" | "project";

  export interface State {
    itemType: ItemType;
    setItemType: (type: ItemType) => void;
    name: string;
    setName: (name: string) => void;
    space: SpaceField.Space | null;
    setSpace: (space: SpaceField.Space | null) => void;
    spaceSearch: SpaceField.SearchSpaceFn;
    accessLevels: PrivacyField.AccessLevels;
    setAccessLevels: (levels: PrivacyField.AccessLevels) => void;
    submit: () => Promise<void>;
    submitting: boolean;
  }
}

// Retry actions belong to the map. The form can close or start a new draft while a save is in flight.
export function useOptimisticCreation() {
  const { t } = useTranslation();
  const notifications = React.useRef<Set<string> | null>(null);
  React.useEffect(() => {
    const active = new Set<string>();
    notifications.current = active;
    return () => {
      notifications.current = null;
      active.forEach(dismissToast);
    };
  }, []);

  function offerRetry(title: string, name: string, retry: () => void) {
    const active = notifications.current;
    if (!active) {
      showErrorToast(title, name);
      return;
    }
    const id = showErrorToast(title, name, {
      duration: Infinity,
      action: {
        label: t("Try again"),
        onClick: () => {
          if (notifications.current?.delete(id)) retry();
        },
      },
    });
    active.add(id);
  }

  return { offerRetry };
}

export function AddItemModal(props: AddItemModal.Props) {
  const { t } = useTranslation();
  const state = useAddItemModalState(props);
  const selectedSpaceId = state.space?.id;
  const showTemplates = state.itemType === "project" && Boolean(selectedSpaceId);
  const handleCreateTemplate =
    props.onCreateProjectTemplate && selectedSpaceId
      ? () => props.onCreateProjectTemplate?.(selectedSpaceId)
      : undefined;

  return (
    <Modal
      isOpen={props.isOpen}
      onClose={props.close}
      size="large"
      closeOnBackdropClick={false}
      testId="add-item-modal"
    >
      <div className="p-4">
        <h1 className="font-bold text-xl w-52">{state.itemType === "goal" ? t("Add goal") : t("Add project")}</h1>

        <div className="mb-2">
          {props.parentGoal && (
            <div className="text-xs text-content-dimmed mb-1">
              <Trans
                i18nKey="Adding under <goal>{{goalName}}</goal>"
                values={{ goalName: props.parentGoal.name }}
                components={{ goal: <span className="font-medium" /> }}
              />
            </div>
          )}
        </div>

        {!props.hideTypeSelector && (
          <RadioGroup
            options={[
              {
                value: "goal",
                label: t("Goal"),
                description: t("big-picture outcome"),
              },
              {
                value: "project",
                label: t("Project"),
                description: t("concrete actions or deliverables"),
              },
            ]}
            value={state.itemType}
            onChange={state.setItemType}
          />
        )}

        <form
          className="mt-6"
          onSubmit={(event: React.FormEvent<HTMLFormElement>) => {
            event.preventDefault();
            void state.submit();
          }}
        >
          <div className="flex flex-col gap-4">
            <TextField
              autofocus
              inputRef={state.nameInputRef}
              label={t("Name")}
              variant="form-field"
              placeholder={
                state.itemType === "goal" ? t("e.g. Increase user acquisition") : t("e.g. Implement new website design")
              }
              text={state.name}
              onChange={state.setName}
              error={state.nameError}
              testId="item-name"
            />

            <SpaceField
              label={t("Space")}
              space={state.space}
              setSpace={state.setSpace}
              search={state.spaceSearch}
              variant="form-field"
              testId="space-field"
              error={state.spaceError}
            />

            {showTemplates && (
              <ProjectTemplateFields
                spaceId={selectedSpaceId}
                templates={props.templates ?? []}
                templateId={state.templateId}
                onTemplateIdChange={state.setTemplateId}
                startDate={state.startDate}
                onStartDateChange={state.setStartDate}
                startDateError={state.startDateError}
                onCreateTemplate={handleCreateTemplate}
              />
            )}

            {props.templateLibraryPath && state.itemType === "project" && (
              <BlackLink to={props.templateLibraryPath} className="text-sm">
                {t("Open template library")}
              </BlackLink>
            )}

            <PrivacyField
              accessLevels={state.accessLevels}
              setAccessLevels={state.setAccessLevels}
              resourceType={state.itemType}
              variant="form-field"
              label={t("Privacy")}
              hideCompanyAccess={state.hideCompanyAccess || state.privacyLoading}
            />
          </div>

          <div className="flex items-center mt-8">
            {!props.hideCreateMore && (
              <SwitchToggle value={state.createMore} setValue={state.setCreateMore} label={t("Create more")} />
            )}

            <div className="flex-1"></div>
            <div className="flex space-x-3">
              <SecondaryButton type="button" data-testid="cancel" size="sm" onClick={props.close}>
                {t("Cancel")}
              </SecondaryButton>

              <PrimaryButton
                type="submit"
                loading={state.submitting}
                disabled={state.privacyLoading}
                testId="submit"
                size="sm"
              >
                {state.itemType === "goal" ? t("Add Goal") : t("Add Project")}
              </PrimaryButton>
            </div>
          </div>
        </form>
      </div>
    </Modal>
  );
}

function useAddItemModalState(props: AddItemModal.Props) {
  const { t } = useTranslation();
  const nameInputRef = React.useRef<HTMLInputElement | HTMLTextAreaElement>(null);
  const [itemType, setItemType] = React.useState<"goal" | "project">(props.initialItemType || "goal");
  const [name, setName] = React.useState("");
  const [space, setSpace] = React.useState<SpaceField.Space | null>(props.space || null);
  const [nameError, setNameError] = React.useState<string | undefined>(undefined);
  const [spaceError, setSpaceError] = React.useState<string | undefined>(undefined);
  const [templateId, setTemplateId] = React.useState(props.initialTemplateId ?? "");
  const [startDate, setStartDate] = React.useState("");
  const [startDateError, setStartDateError] = React.useState<string | undefined>(undefined);
  const [createMore, setCreateMore] = React.useState(false);

  const [accessLevels, setAccessLevels] = React.useState<PrivacyField.AccessLevels>({
    company: props.hideCompanyAccess ? "no_access" : "edit",
    space: "edit",
  });

  const [privacy, setPrivacy] = React.useState<{ id: string; private: boolean }>();
  const spaceId = space?.id;
  React.useEffect(() => {
    if (!props.isOpen || !spaceId || !props.getSpacePrivacy) return;
    let active = true;
    const resolve = (isPrivate: boolean) => {
      if (active) setPrivacy({ id: spaceId, private: isPrivate });
    };
    props.getSpacePrivacy(spaceId).then(resolve, () => resolve(true));
    return () => {
      active = false;
    };
  }, [spaceId, props.isOpen, props.getSpacePrivacy]);
  const privacyLoading = Boolean(props.getSpacePrivacy && spaceId && privacy?.id !== spaceId);
  const hideCompanyAccess = Boolean(props.hideCompanyAccess || (privacy?.id === spaceId && privacy?.private));

  const [submitting, setSubmitting] = React.useState(false);

  const handleSetItemType = React.useCallback((type: "goal" | "project") => {
    setItemType(type);
    if (type === "goal") {
      setTemplateId("");
      setStartDate("");
      setStartDateError(undefined);
    }
  }, []);

  const handleSetSpace = React.useCallback((nextSpace: SpaceField.Space | null) => {
    setSpace(nextSpace);
    setTemplateId("");
    setStartDate("");
    setStartDateError(undefined);
  }, []);

  React.useEffect(() => {
    if (props.isOpen) {
      setItemType(props.initialItemType || "goal");
      setTemplateId(props.initialTemplateId ?? "");
      setStartDate("");
      setStartDateError(undefined);
    }
  }, [props.isOpen, props.initialItemType, props.initialTemplateId]);

  React.useEffect(() => {
    if (hideCompanyAccess && accessLevels.company !== "no_access") {
      setAccessLevels((levels) => ({ ...levels, company: "no_access" }));
    }
  }, [hideCompanyAccess, accessLevels.company]);

  const validate = (): boolean => {
    let ok = true;

    if (name.trim() === "") {
      setNameError(t("Cannot be empty"));
      ok = false;
    } else {
      setNameError(undefined);
    }

    if (!space) {
      setSpaceError(t("Please select a space"));
      ok = false;
    } else {
      setSpaceError(undefined);
    }

    if (itemType === "project" && templateId && !startDate) {
      setStartDateError(t("Select a project start date."));
      ok = false;
    } else {
      setStartDateError(undefined);
    }

    return ok;
  };

  function resetAfterSubmit() {
    setName("");
    setNameError(undefined);
    setSpaceError(undefined);
    setStartDateError(undefined);
    if (createMore) {
      requestAnimationFrame(() => nameInputRef.current?.focus());
    } else {
      setSpace(props.space || null);
      setTemplateId("");
      setStartDate("");
      if (!props.keepOpenAfterSave) props.close();
    }
    if (!props.keepOpenAfterSave) setSubmitting(false);
  }

  const submit = async () => {
    if (privacyLoading || !validate() || !space) return;

    const attrs: AddItemModal.SaveProps = {
      name: name.trim(),
      type: itemType,
      space,
      accessLevels: hideCompanyAccess ? { ...accessLevels, company: "no_access" } : accessLevels,
      parentId: props.parentGoal?.id ?? null,
      ...(itemType === "project" && templateId ? { templateId, startDate } : {}),
    };

    if (props.optimistic) resetAfterSubmit();
    else setSubmitting(true);
    await save(attrs);
  };

  async function save(attrs: AddItemModal.SaveProps) {
    try {
      const result = await props.save(attrs);
      await props.onSaved?.(attrs.type, result.id);
      if (!props.optimistic) resetAfterSubmit();
    } catch (error) {
      console.error("Failed to create item:", error);
      const failureMessage =
        attrs.type === "goal" ? t("Failed to create the goal.") : t("Failed to create the project.");

      if (isPermissionDenied(error)) {
        showErrorToast(
          failureMessage,
          t(
            "You don't have permission to create goals or projects in this space. Choose another space or ask a space manager for Edit access.",
          ),
        );
      } else if (props.optimistic) {
        props.optimistic.offerRetry(failureMessage, attrs.name, () => void save(attrs));
      } else {
        showErrorToast(t("Network error"), failureMessage);
      }
      if (!props.optimistic) setSubmitting(false);
    }
  }

  return {
    createMore,
    setCreateMore,

    nameInputRef,
    name,
    setName,
    itemType,
    setItemType: handleSetItemType,
    space,
    setSpace: handleSetSpace,
    nameError,
    spaceError,
    templateId,
    setTemplateId,
    startDate,
    setStartDate,
    startDateError,
    spaceSearch: props.spaceSearch,
    hideCompanyAccess,
    privacyLoading,
    accessLevels,
    setAccessLevels,
    submit,
    submitting,
  };
}

function isPermissionDenied(error: unknown): boolean {
  if (!error || typeof error !== "object" || !("response" in error)) return false;
  const response = error.response;
  return !!response && typeof response === "object" && "status" in response && response.status === 403;
}

interface RadioCardOption {
  value: "goal" | "project";
  label: string;
  description: string;
}

interface RadioGroupProps {
  options: RadioCardOption[];
  value: "goal" | "project";
  onChange: (value: "goal" | "project") => void;
}

function RadioGroup({ options, value, onChange }: RadioGroupProps) {
  return (
    <fieldset className="w-full">
      <div role="radiogroup" aria-labelledby="item-type-label">
        {options.map((option) => (
          <label
            key={option.value}
            className="flex items-center cursor-pointer py-0.5"
            data-test-id={`type-${option.value}`}
          >
            <input
              type="radio"
              name="item-type"
              value={option.value}
              checked={value === option.value}
              onChange={() => onChange(option.value)}
              className="form-radio accent-indigo-500 mr-2"
              aria-checked={value === option.value}
            />
            <div className="text-sm">
              <span className="font-medium">{option.label}</span>
              <span className="text-content-dimmed"> - {option.description}</span>
            </div>
          </label>
        ))}
      </div>
    </fieldset>
  );
}
