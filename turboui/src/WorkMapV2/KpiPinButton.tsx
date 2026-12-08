import React from "react";
import { useTranslation } from "react-i18next";
import type { WorkMapKpi } from "../ApiTypes";
import { UnstyledButton } from "../Button/UnstalyedButton";
import { Tooltip } from "../Tooltip";
import { IconPin } from "../icons";

export type TogglePin = (kpi: WorkMapKpi, event: React.MouseEvent<HTMLButtonElement>) => void;

export function KpiPinButton({
  kpi,
  pinned,
  atLimit = false,
  onToggle,
}: {
  kpi: WorkMapKpi;
  pinned: boolean;
  atLimit?: boolean;
  onToggle: TogglePin;
}) {
  const { t } = useTranslation();

  const button = (
    <UnstyledButton
      testId={`${pinned ? "unpin" : "pin"}-${kpi.id}`}
      ariaLabel={pinned ? t("Unpin {{name}}", { name: kpi.name }) : t("Pin {{name}}", { name: kpi.name })}
      aria-pressed={pinned}
      disabled={atLimit}
      onClick={(event) => onToggle(kpi, event)}
      className={`rounded p-1.5 disabled:opacity-40 disabled:pointer-events-none ${pinned ? "bg-surface-accent text-link-base" : "text-content-dimmed hover:bg-surface-accent"}`}
    >
      <IconPin size={15} aria-hidden />
    </UnstyledButton>
  );

  if (!atLimit) return button;

  return (
    <Tooltip size="sm" content={t("You can pin up to 3 KPIs at a time.")}>
      <span tabIndex={0} className="inline-flex">
        {button}
      </span>
    </Tooltip>
  );
}
