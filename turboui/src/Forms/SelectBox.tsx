import { portalPosition, useEmbedding } from "../Embedding";
import { useSelectLocalization } from "../SelectLocalization";
import * as React from "react";
import Select, { type SelectComponentsConfig, type GroupBase, type StylesConfig } from "react-select";

import { createTestId } from "../TestableElement";
import classNames from "../utils/classnames";
import { useFieldError, useFieldValue } from "./context";
import { InputField } from "./FieldGroup";
import type { SelectBoxOption, SelectBoxProps } from "./types";

export function SelectBox(props: SelectBoxProps) {
  const { field, label, labelIcon, hidden, required } = props;
  const error = useFieldError(field);

  return (
    <InputField field={field} label={label} labelIcon={labelIcon} error={error} hidden={hidden} required={required}>
      <SelectBoxInput {...props} />
    </InputField>
  );
}

function SelectBoxInput({ field, ...props }: SelectBoxProps) {
  const [value, setValue] = useFieldValue(field);
  const error = useFieldError(field);

  return <SelectBoxControl {...props} id={field} value={value} onChange={setValue} error={!!error} />;
}

interface SelectBoxControlProps extends Omit<SelectBoxProps, "field" | "label" | "labelIcon" | "hidden" | "required"> {
  id: string;
  value: unknown;
  onChange: (value: SelectBoxOption["value"] | undefined) => void;
  error?: boolean;
  components?: SelectComponentsConfig<SelectBoxOption, false, GroupBase<SelectBoxOption>>;
}

// The select box without a Forms context, for forms that keep their own state.
export function SelectBoxControl({
  id,
  value,
  onChange,
  error,
  placeholder,
  options,
  portalMenu,
  searchable,
  maxMenuHeight,
  components,
}: SelectBoxControlProps) {
  const embedding = useEmbedding();
  const localization = useSelectLocalization<SelectBoxOption>();

  return (
    <div data-test-id={createTestId(id)} className="min-w-0 flex-1">
      <Select
        {...localization}
        inputId={id}
        components={components}
        isSearchable={searchable}
        maxMenuHeight={maxMenuHeight}
        menuPosition={portalMenu ? "fixed" : undefined}
        menuPlacement={portalMenu ? "auto" : undefined}
        menuPortalTarget={
          portalMenu && typeof document !== "undefined" ? (embedding?.portalContainer ?? document.body) : undefined
        }
        unstyled={true}
        className="min-w-0 flex-1"
        placeholder={placeholder ?? localization.placeholder}
        classNames={selectBoxClassNames(!!error)}
        value={options.find(({ value: optionValue }) => optionValue === value)}
        onChange={(option) => onChange(option?.value)}
        options={options}
        formatOptionLabel={(option, { context }) =>
          context === "menu" ? (
            <span data-test-id={createTestId(id, "option", String(option.value))}>{option.label}</span>
          ) : (
            option.label
          )
        }
        styles={selectBoxStyles(embedding?.portalContainer)}
      />
    </div>
  );
}

function selectBoxClassNames(error: boolean) {
  return {
    control: ({ isFocused }: { isFocused: boolean }) => selectBoxControlStyles(isFocused, error),
    menu: () => "bg-surface-base text-content-accent border border-surface-outline rounded-lg mt-1",
    option: selectBoxOptionStyles,
  };
}

function selectBoxControlStyles(isFocused: boolean, error: boolean) {
  if (error) {
    return "bg-surface-base placeholder-content-dimmed border border-red-500 rounded-lg px-3 flex-1";
  }

  if (isFocused) {
    return "bg-surface-base placeholder-content-subtle border-2 border-blue-600 rounded-lg px-3";
  }

  return "bg-surface-base placeholder-content-dimmed border border-surface-outline rounded-lg px-3 flex-1";
}

function selectBoxOptionStyles({ isFocused }: { isFocused: boolean }) {
  return classNames({
    "px-3 py-2 hover:bg-surface-accent cursor-pointer": true,
    "bg-surface-accent": isFocused,
  });
}

function selectBoxStyles(container?: HTMLElement): StylesConfig<SelectBoxOption, false> {
  return {
    menuPortal: (provided) => ({
      ...provided,
      ...portalPosition(
        { left: Number(provided.left), top: Number(provided.top), width: Number(provided.width) },
        container,
      ),
      zIndex: 60,
    }),
    valueContainer: (provided) => ({ ...provided, minWidth: 0 }),
    singleValue: (provided) => ({
      ...provided,
      whiteSpace: "normal",
      overflowWrap: "anywhere",
      overflow: "visible",
      textOverflow: "clip",
    }),
    option: (provided) => ({ ...provided, whiteSpace: "normal", overflowWrap: "anywhere" }),
    input: (provided) => ({
      ...provided,
      "input:focus": {
        boxShadow: "none",
      },
    }),
  };
}
