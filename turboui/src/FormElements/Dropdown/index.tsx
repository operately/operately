import * as React from "react";
import * as Popover from "@radix-ui/react-popover";
import { useTranslation } from "react-i18next";
import { IconChevronDown } from "../../icons";
import { translationText } from "../../i18n";

export namespace Dropdown {
  export interface Item {
    id: string;
    name: string;
    testId?: string;
  }

  export interface Props<T extends Item> {
    items: T[];
    value: string;
    onSelect: (item: T) => void;
    onOpen?: () => void;
    placeholder?: string;
    testId?: string;
    error?: string;
    id?: string;
    ariaLabelledBy?: string;
  }
}

export function Dropdown<T extends Dropdown.Item>({
  items,
  value,
  onSelect,
  onOpen,
  placeholder,
  testId,
  error,
  id,
  ariaLabelledBy,
}: Dropdown.Props<T>) {
  const { t } = useTranslation();
  const resolvedPlaceholder = placeholder ?? translationText(t("Select an option"));
  const [isOpen, setIsOpen] = React.useState(false);
  const [triggerWidth, setTriggerWidth] = React.useState<number | null>(null);
  const triggerRef = React.useRef<HTMLButtonElement>(null);
  const selectedItemRef = React.useRef<HTMLButtonElement>(null);
  const selectedItem = items.find((item) => item.id === value);
  const selectedLabel = selectedItem?.name || resolvedPlaceholder;

  React.useEffect(() => {
    if (triggerRef.current) {
      setTriggerWidth(triggerRef.current.offsetWidth);
    }
  }, []);

  React.useEffect(() => {
    if (!isOpen) return;

    const frame = requestAnimationFrame(() => {
      selectedItemRef.current?.scrollIntoView({ block: "nearest" });
    });

    return () => cancelAnimationFrame(frame);
  }, [isOpen, value]);

  return (
    <div>
      <Popover.Root
        open={isOpen}
        onOpenChange={(open) => {
          setIsOpen(open);
          if (open) onOpen?.();
        }}
      >
        <Popover.Trigger asChild>
          <button
            ref={triggerRef}
            id={id}
            type="button"
            aria-labelledby={ariaLabelledBy}
            className={`w-full text-left border rounded px-2 py-1.5 text-sm bg-surface-base text-content-base focus:outline-none focus:ring-0 hover:bg-surface-dimmed flex items-center justify-between ${
              error ? "border-content-error" : "border-surface-outline"
            }`}
            data-test-id={testId}
          >
            <span>{selectedLabel}</span>
            <IconChevronDown size={16} className="text-content-subtle" />
          </button>
        </Popover.Trigger>

        <Popover.Content
          className="z-50 bg-surface-base border border-surface-outline rounded shadow-lg p-1"
          style={{ width: triggerWidth ? `${triggerWidth}px` : "auto" }}
          side="bottom"
          align="start"
          sideOffset={4}
        >
          <div className="overflow-y-auto max-h-48">
            {items.map((item) => (
              <button
                key={item.id}
                ref={item.id === value ? selectedItemRef : undefined}
                type="button"
                className={`w-full text-left px-3 py-2 text-sm cursor-pointer ${
                  item.id === value ? "bg-surface-dimmed font-medium" : "hover:bg-surface-dimmed"
                }`}
                onClick={() => {
                  onSelect(item);
                  setIsOpen(false);
                }}
                data-test-id={item.testId}
              >
                {item.name}
              </button>
            ))}
          </div>
        </Popover.Content>
      </Popover.Root>
      {error && <div className="text-xs text-content-error mt-1">{error}</div>}
    </div>
  );
}
