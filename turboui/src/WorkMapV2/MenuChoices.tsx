import React from "react";
import { CheckboxItem, ItemIndicator, Group, Label } from "../Embedding/DropdownMenu";
import { IconCheck } from "../icons";
import { MenuSeparator, SubMenu } from "../Menu";
import { useWindowSizeBreakpoints } from "../utils/useWindowSizeBreakpoint";

export function ChoiceGroup({
  label,
  valueLabel,
  children,
}: React.PropsWithChildren<{ label: string; valueLabel?: string }>) {
  const compact = useWindowSizeBreakpoints() === "xs";
  if (compact)
    return (
      <Group aria-label={label}>
        <Label className="flex items-baseline justify-between gap-2 px-3 font-semibold">
          {label}
          {valueLabel && <span className="text-xs font-normal text-content-dimmed">{valueLabel}</span>}
        </Label>
        {children}
        <MenuSeparator />
      </Group>
    );
  return (
    <SubMenu
      label={label}
      valueLabel={valueLabel && <span className="text-[13px] text-content-dimmed">{valueLabel}</span>}
    >
      {children}
    </SubMenu>
  );
}

export function CheckChoice({
  label,
  checked,
  expanded,
  onChange,
}: {
  label: React.ReactNode;
  checked: boolean;
  expanded?: boolean;
  onChange?: () => void;
}) {
  const disclosure = expanded !== undefined;
  return (
    <CheckboxItem
      checked={checked}
      role={disclosure ? "menuitem" : "menuitemcheckbox"}
      aria-checked={disclosure ? undefined : checked}
      aria-expanded={expanded}
      disabled={!onChange}
      className="flex cursor-pointer items-center justify-between gap-2 rounded px-3 py-2 text-sm outline-none data-[highlighted]:bg-surface-highlight data-[disabled]:text-content-dimmed"
      onSelect={(e) => e.preventDefault()}
      onCheckedChange={onChange}
    >
      {label}
      <ItemIndicator>
        <IconCheck size={15} />
      </ItemIndicator>
    </CheckboxItem>
  );
}
