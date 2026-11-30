import React, { forwardRef, useEffect, useImperativeHandle, useRef, useState } from "react";
import { useTranslation } from "react-i18next";
import { IconCircle } from "../../icons";
import { UnstyledButton } from "../../Button/UnstalyedButton";
import { PrimaryButton } from "../../Button";
import { translationText } from "../../i18n";

export interface InlineTaskCreatorProps {
  onCreate: (name: string) => void;
  onRequestAdvanced?: () => void;
  onCancel?: () => void;
  placeholder?: string;
  testId?: string;
  autoFocus?: boolean;
}

export interface InlineTaskCreatorHandle {
  focus: () => void;
}

export const InlineTaskCreator = forwardRef<InlineTaskCreatorHandle, InlineTaskCreatorProps>(
  ({ onCreate, onRequestAdvanced, onCancel, placeholder, testId, autoFocus }, ref) => {
    const { t } = useTranslation();
    const [name, setName] = useState("");
    const inputRef = useRef<HTMLInputElement | null>(null);
    const inputPlaceholder = placeholder ?? translationText(t("Task name"));

    useImperativeHandle(ref, () => ({
      focus: () => {
        inputRef.current?.focus();
      },
    }));

    useEffect(() => {
      if (!autoFocus) return;

      const input = inputRef.current;
      input?.focus();

      if (
        typeof window !== "undefined" &&
        typeof window.matchMedia === "function" &&
        window.matchMedia("(max-width: 639px)").matches
      ) {
        input?.scrollIntoView({ block: "center", inline: "nearest" });
      }
    }, [autoFocus]);

    const submit = () => {
      const trimmed = name.trim();
      if (!trimmed) return;

      onCreate(trimmed);
      // Clear and keep focus for rapid entry
      setName("");
      inputRef.current?.focus();
    };

    const onKeyDown = (e: React.KeyboardEvent<HTMLInputElement>) => {
      if (e.key === "Enter") {
        if (e.shiftKey && onRequestAdvanced) {
          e.preventDefault();
          onRequestAdvanced();
          return;
        }

        e.preventDefault();
        submit();
      } else if (e.key === "Escape") {
        setName("");
        (e.target as HTMLInputElement)?.blur();
        onCancel?.();
      }
    };

    return (
      <div className="flex items-center gap-1.5 bg-surface-highlight px-4 py-1.5 focus-within:shadow-[inset_2px_0_var(--color-brand-1)]">
        <IconCircle size={16} aria-hidden="true" className="shrink-0 text-content-subtle" />
        <input
          ref={inputRef}
          value={name}
          onChange={(e) => setName(e.target.value)}
          onKeyDown={onKeyDown}
          placeholder={inputPlaceholder}
          aria-label={translationText(t("Add task"))}
          data-test-id={testId || "inline-task-title"}
          className="min-w-0 flex-1 bg-transparent py-1 text-base font-medium text-content-base placeholder:text-content-dimmed focus:outline-none sm:text-sm"
        />
        <PrimaryButton size="xs" disabled={!name.trim()} onClick={submit} className="min-h-11 sm:min-h-0">
          <span className="flex items-center gap-1.5">
            {t("Add")}
            <span aria-hidden="true" className="hidden sm:inline">
              ↵
            </span>
          </span>
        </PrimaryButton>
        <UnstyledButton
          className="min-h-11 shrink-0 rounded-md px-2 py-1 text-sm font-semibold text-content-dimmed hover:bg-surface-accent hover:text-content-base sm:min-h-0"
          onClick={() => {
            setName("");
            onCancel?.();
          }}
        >
          {t("Cancel")}
        </UnstyledButton>
      </div>
    );
  },
);

InlineTaskCreator.displayName = "InlineTaskCreator";
