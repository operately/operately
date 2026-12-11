import React from "react";

import { useFieldValue } from "./context";
import { InputField } from "./FieldGroup";
import type { CheckboxInputProps } from "./types";

export function CheckboxInput({ field, label, hidden, options }: CheckboxInputProps) {
  return (
    <InputField field={field} label={label} hidden={hidden}>
      <div className="mt-1 flex flex-col">
        {options.map((option) => (
          <Checkbox key={option.value} field={field} value={option.value} label={option.label} />
        ))}
      </div>
    </InputField>
  );
}

function Checkbox({ field, value, label }: { field: string; value: string; label: string }) {
  const [checkedValues, setCheckedValues] = useFieldValue<string[]>(field);

  const handleChange = () => {
    const currentValues = checkedValues ?? [];

    if (currentValues.includes(value)) {
      setCheckedValues(currentValues.filter((item) => item !== value));
    } else {
      setCheckedValues([...currentValues, value]);
    }
  };

  return (
    <label className="flex min-h-9 cursor-pointer items-center gap-2 rounded-md px-2 hover:bg-surface-dimmed has-disabled:cursor-default">
      <input
        data-test-id={field + "-" + value}
        name={field}
        type="checkbox"
        className="size-4 shrink-0 cursor-inherit appearance-auto accent-blue-600"
        value={value}
        onChange={handleChange}
        checked={(checkedValues ?? []).includes(value)}
      />

      <span className="text-content-accent">{label}</span>
    </label>
  );
}
