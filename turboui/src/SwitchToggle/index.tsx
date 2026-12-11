import React from "react";

import * as Switch from "@radix-ui/react-switch";
import { TestableElement } from "../TestableElement";

export function SwitchToggle({ label, value, setValue, testId, labelHidden, disabled }: SwitchToggle.Props) {
  const toggleLabelClass = labelHidden ? "sr-only" : "ml-3 text-sm text-content-base cursor-pointer select-none";

  return (
    <div className="flex items-center">
      <Switch.Root
        aria-label={label}
        checked={value}
        disabled={disabled}
        onCheckedChange={setValue}
        className={`w-11 h-6 rounded-full relative outline-none cursor-pointer focus:ring-2 focus:ring-primary-base focus:ring-offset-2 transition-all duration-200 disabled:cursor-default disabled:opacity-60 ${
          value ? "bg-brand-1" : "bg-content-dimmed"
        }`}
      >
        <Switch.Thumb
          data-test-id={testId}
          className="block w-5 h-5 bg-brand-2 border border-stroke-base rounded-full shadow-md transform transition-all duration-200 translate-x-0.5 will-change-transform data-[state=checked]:translate-x-[22px]"
        />
      </Switch.Root>
      {labelHidden ? null : (
        <label className={toggleLabelClass} onClick={disabled ? undefined : () => setValue(!value)}>
          {label}
        </label>
      )}
    </div>
  );
}

export namespace SwitchToggle {
  export interface Props extends TestableElement {
    label: string;
    value: boolean;
    setValue: (value: boolean) => void;
    labelHidden?: boolean;
    disabled?: boolean;
  }
}
