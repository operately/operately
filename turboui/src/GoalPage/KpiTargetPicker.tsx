import React from "react";
import { useTranslation } from "react-i18next";
import { SecondaryButton, secondaryButtonClassName } from "../Button";
import { UnstyledButton } from "../Button/UnstalyedButton";
import * as Popover from "../Embedding/Popover";
import { Input } from "../Forms";
import type { GoalTargetList } from "../GoalTargetList";
import type { KpiTargetEditor } from "./KpiTargetForm";
import { mobileActionClassName } from "./mobileActionClassName";

export function KpiTargetPicker({
  editor,
  target,
  label,
}: {
  editor: KpiTargetEditor;
  target?: GoalTargetList.Target;
  label?: string;
}) {
  const { t } = useTranslation();
  const { picker } = editor;
  const groups = new Map<string, NonNullable<typeof picker>["items"]>();
  for (const kpi of picker?.items ?? []) {
    const group = groups.get(kpi.spaceId);
    if (group) group.push(kpi);
    else groups.set(kpi.spaceId, [kpi]);
  }

  return (
    <Popover.Root open={!!picker} onOpenChange={(open) => editor.search(open ? { query: "", offset: 0 } : null)}>
      <Popover.Trigger
        type="button"
        data-test-id="link-kpi-target"
        className={secondaryButtonClassName({
          size: label ? "sm" : "xxs",
          className: label ? "min-h-11 w-full sm:min-h-0" : mobileActionClassName,
        })}
      >
        <span className="block truncate text-start">{label ?? t("Link KPI")}</span>
      </Popover.Trigger>
      {picker && (
        <Popover.Portal>
          <Popover.Content
            aria-label={t("Search KPIs")}
            align="start"
            sideOffset={4}
            className="z-50 w-72 max-w-[90vw] space-y-2 rounded-lg border border-surface-outline bg-surface-base p-2 text-sm shadow-lg"
          >
            <Input
              aria-label={t("Search KPIs")}
              placeholder={t("Search KPIs")}
              value={picker.query}
              onChange={(event) => editor.search({ query: event.target.value, offset: 0 })}
            />
            <div className="max-h-64 overflow-y-auto">
              {picker.error ? (
                <SecondaryButton size="xs" onClick={picker.retry}>
                  {t("Retry")}
                </SecondaryButton>
              ) : picker.loading ? (
                <p role="status">{t("Loading…")}</p>
              ) : groups.size === 0 ? (
                <p role="status">{t("No options")}</p>
              ) : (
                [...groups.entries()].map(([spaceId, items]) => (
                  <div key={spaceId}>
                    <h3 className="px-2 pt-2 text-xs font-semibold text-content-dimmed">{items[0]?.spaceName}</h3>
                    {items.map((item) => (
                      <UnstyledButton
                        key={item.id}
                        testId={`choose-target-${item.id}`}
                        className="block w-full break-words rounded px-2 py-1 text-left hover:bg-surface-highlight focus-visible:bg-surface-highlight"
                        onClick={() => editor.open(item, target)}
                      >
                        {item.name}
                      </UnstyledButton>
                    ))}
                  </div>
                ))
              )}
            </div>
            {(picker.offset > 0 || picker.hasMore) && (
              <div className="flex justify-between">
                <SecondaryButton
                  size="xxs"
                  disabled={!picker.offset}
                  onClick={() => editor.search({ query: picker.query, offset: Math.max(0, picker.offset - 50) })}
                >
                  {t("Previous")}
                </SecondaryButton>
                <SecondaryButton
                  size="xxs"
                  disabled={!picker.hasMore}
                  onClick={() => editor.search({ query: picker.query, offset: picker.offset + picker.items.length })}
                >
                  {t("Next")}
                </SecondaryButton>
              </div>
            )}
          </Popover.Content>
        </Popover.Portal>
      )}
    </Popover.Root>
  );
}
