import * as React from "react";
import * as Popover from "@radix-ui/react-popover";
import { useTranslation } from "react-i18next";
import type { TaskStatusDisplayColor } from "../ApiTypes";
import { UnstyledButton } from "../Button/UnstalyedButton";
import { IconCheck } from "../icons";
import { StatusSelector } from "../StatusSelector";
import { createTestId } from "../TestableElement";
import classNames from "../utils/classnames";
import { STATUS_TYPES, type StatusAppearance } from "./utils";

export type StatusAppearancePickerProps = {
  value: StatusAppearance;
  onChange: (appearance: StatusAppearance) => void;
  testId?: string;
};

export function StatusAppearancePicker({ value, onChange, testId }: StatusAppearancePickerProps) {
  const { t } = useTranslation();
  const [isOpen, setIsOpen] = React.useState(false);
  const CurrentIcon = StatusSelector.STATUS_ICON_COMPONENTS[value.icon];
  const currentColor = StatusSelector.displayColor(value);
  const typeLabels = {
    gray: t("Not started"),
    blue: t("In progress"),
    green: t("Done"),
    red: t("Canceled"),
  };
  const colorLabels = {
    gray: t("Gray"),
    blue: t("Blue"),
    green: t("Green"),
    red: t("Red"),
    orange: t("Orange"),
    yellow: t("Yellow"),
    purple: t("Purple"),
    pink: t("Pink"),
    teal: t("Teal"),
  } satisfies Record<TaskStatusDisplayColor, string>;

  function selectColor(displayColor: TaskStatusDisplayColor | null) {
    onChange({ ...value, displayColor });
    setIsOpen(false);
  }

  return (
    <Popover.Root open={isOpen} onOpenChange={setIsOpen}>
      <Popover.Trigger
        className="flex items-center justify-center p-1 rounded-md hover:bg-surface-dimmed transition"
        aria-label={t("Select status color and icon")}
        data-test-id={testId}
      >
        <CurrentIcon size={16} className={StatusSelector.STATUS_COLOR_MAP[currentColor].iconClass} />
      </Popover.Trigger>
      <Popover.Portal>
        <Popover.Content
          className="rounded-lg border border-surface-outline bg-surface-base shadow-xl p-3 w-72 z-50 text-content-base"
          sideOffset={8}
          align="start"
          collisionPadding={8}
        >
          <div role="group" aria-label={t("Status type")}>
            <div className="mb-1 px-1 text-xs font-medium text-content-dimmed">{t("Status type")}</div>
            {Object.values(STATUS_TYPES).map((preset) => {
              const Icon = StatusSelector.STATUS_ICON_COMPONENTS[preset.icon];
              const selected = preset.color === value.color;
              return (
                <UnstyledButton
                  key={preset.color}
                  aria-pressed={selected}
                  onClick={() => onChange({ ...preset, displayColor: value.displayColor })}
                  className={classNames(
                    "flex w-full items-center gap-2 rounded-md px-2 py-1.5 text-sm hover:bg-surface-dimmed",
                    selected && "bg-surface-dimmed",
                  )}
                  testId={createTestId("status-appearance-option", preset.color)}
                >
                  <Icon size={16} className={StatusSelector.STATUS_COLOR_MAP[preset.color].iconClass} />
                  {typeLabels[preset.color]}
                  {selected && <IconCheck size={14} className="ml-auto" />}
                </UnstyledButton>
              );
            })}
          </div>
          <div role="group" aria-label={t("Color")} className="mt-2 border-t border-stroke-base pt-2">
            <div className="flex items-center justify-between px-1 mb-1 text-xs font-medium">
              <span className="text-content-dimmed">{t("Color")}</span>
              <UnstyledButton
                className="text-link-base hover:underline disabled:text-content-dimmed disabled:no-underline"
                onClick={() => selectColor(null)}
                disabled={!value.displayColor}
                testId="status-display-color-default"
              >
                {t("Default")}
              </UnstyledButton>
            </div>
            <div className="grid grid-cols-9">
              {(Object.keys(colorLabels) as TaskStatusDisplayColor[]).map((color) => (
                <UnstyledButton
                  key={color}
                  ariaLabel={colorLabels[color]}
                  aria-pressed={color === currentColor}
                  testId={createTestId("status-display-color", color)}
                  className={classNames(
                    "group/swatch flex h-8 items-center justify-center rounded",
                    StatusSelector.STATUS_COLOR_MAP[color].iconClass,
                  )}
                  onClick={() => selectColor(color)}
                >
                  <span className="flex h-5 w-5 items-center justify-center rounded-full bg-current group-hover/swatch:ring-2 ring-offset-2 ring-offset-surface-base ring-current">
                    {color === currentColor && <IconCheck size={14} stroke={3} className="text-surface-base" />}
                  </span>
                </UnstyledButton>
              ))}
            </div>
          </div>
        </Popover.Content>
      </Popover.Portal>
    </Popover.Root>
  );
}
