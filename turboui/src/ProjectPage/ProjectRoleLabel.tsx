import React from "react";
import { useTranslation } from "react-i18next";
import { Label } from "../Forms/Label";
import { SelectPerson } from "../Forms/SelectPerson";
import type { SelectPersonProps } from "../Forms/types";
import { IconInfoCircle } from "../icons";
import { Tooltip } from "../Tooltip";

type ProjectRole = "champion" | "reviewer";

export function ProjectRoleSelect({
  role,
  ...props
}: { role: ProjectRole } & Omit<SelectPersonProps, "field" | "label">) {
  return (
    <div className="flex min-w-0 flex-col gap-0.5">
      <ProjectRoleLabel role={role} formLabel />
      <SelectPerson {...props} field={role} />
    </div>
  );
}

export function ProjectRoleLabel({ role, formLabel }: { role: ProjectRole; formLabel?: boolean }) {
  const { t } = useTranslation();
  const champion = role === "champion";
  const label = champion ? t("Champion") : t("Reviewer");
  const title = champion ? t("Project champion") : t("Project reviewer");
  const description = champion
    ? t("This person leads the project and posts progress updates.")
    : t("Provides feedback throughout the project, and is responsible for acknowledging weekly check-ins.");

  return (
    <div className="flex items-center gap-2">
      {formLabel ? <Label field={role} label={label} /> : <span>{label}</span>}
      <Tooltip
        content={
          <div className="max-w-xs">
            <div className="font-semibold mb-2">{title}</div>
            <div className="text-sm">{description}</div>
          </div>
        }
      >
        <IconInfoCircle
          role="img"
          tabIndex={0}
          aria-label={title}
          aria-hidden={false}
          className="w-4 h-4 text-content-dimmed cursor-help"
        />
      </Tooltip>
    </div>
  );
}
