import React from "react";
import { useTranslation } from "react-i18next";
import type { Person, WorkMapItem } from "../ApiTypes";
import { Avatar } from "../Avatar";
import { SecondaryButton } from "../Button";
import { UnstyledButton } from "../Button/UnstalyedButton";
import { BlackLink } from "../Link";
import { IconBriefcase, IconChecklist, IconChevronRight, IconTarget } from "../icons";

export namespace PersonPreviewContext {
  export type WorkItem = Pick<WorkMapItem, "id" | "name" | "itemPath">;
  export type Work = Record<"project" | "goal" | "task", WorkItem[]>;

  export interface Props {
    manager?: Person | null;
    reports: Person[];
    onColleagueSelect: (person: Person) => void;
    work: Work;
    loading: boolean;
    retry?: () => void;
  }
}

export function PersonPreviewContext({
  manager,
  reports,
  onColleagueSelect,
  work,
  loading,
  retry,
}: PersonPreviewContext.Props) {
  const { t } = useTranslation();
  const hasWork = work.goal.length > 0 || work.project.length > 0 || work.task.length > 0;

  return (
    <>
      <section>
        <h3 className="mb-2 text-sm font-semibold">{t("Active work")}</h3>
        {retry ? (
          <div className="flex flex-wrap items-center gap-2">
            <p role="alert" className="text-sm text-content-dimmed">
              {t("Could not load work.")}
            </p>
            <SecondaryButton size="xxs" onClick={retry}>
              {t("Try again")}
            </SecondaryButton>
          </div>
        ) : loading ? (
          <p role="status" className="text-sm text-content-dimmed">
            {t("Loading...")}
          </p>
        ) : hasWork ? (
          <div className="space-y-3">
            <WorkGroup label={t("Goals")} items={work.goal} icon={IconTarget} />
            <WorkGroup label={t("Projects")} items={work.project} icon={IconBriefcase} />
            <WorkGroup label={t("Tasks")} items={work.task} icon={IconChecklist} />
          </div>
        ) : (
          <p className="text-sm text-content-dimmed">{t("None")}</p>
        )}
      </section>

      {manager && (
        <section>
          <h3 className="mb-2 text-sm font-semibold">{t("Manager")}</h3>
          <ColleagueButton person={manager} onSelect={() => onColleagueSelect(manager)} />
        </section>
      )}

      {reports.length > 0 && (
        <section>
          <h3 className="mb-2 text-sm font-semibold">{t("Direct reports")}</h3>
          <ul className="flex flex-wrap gap-2">
            {reports.map((report) => (
              <li key={report.id} className="min-w-0 max-w-full">
                <ColleagueButton person={report} onSelect={() => onColleagueSelect(report)} />
              </li>
            ))}
          </ul>
        </section>
      )}
    </>
  );
}

function ColleagueButton({ person, onSelect }: { person: Person; onSelect: () => void }) {
  return (
    <UnstyledButton
      ariaLabel={person.fullName}
      onClick={onSelect}
      className="flex min-h-8 w-fit max-w-full cursor-pointer items-center gap-2 rounded-md border border-surface-outline px-2 py-1 text-left text-sm hover:bg-surface-accent focus-visible:ring-2 focus-visible:ring-brand-1"
    >
      <span className="flex shrink-0" aria-hidden="true">
        <Avatar person={person} size={24} />
      </span>
      <span className="min-w-0 break-words">{person.fullName}</span>
      <IconChevronRight size={14} className="shrink-0 text-content-dimmed" aria-hidden="true" />
    </UnstyledButton>
  );
}

function WorkGroup({
  label,
  items,
  icon: Icon,
}: {
  label: string;
  items: PersonPreviewContext.WorkItem[];
  icon: typeof IconBriefcase;
}) {
  if (items.length === 0) return null;

  return (
    <div>
      <h4 className="mb-1 text-xs font-semibold text-content-dimmed">{label}</h4>
      <ul>
        {items.map((item) => (
          <li key={item.id}>
            <BlackLink
              to={item.itemPath}
              underline="hover"
              className="flex w-fit items-start gap-2 rounded-md py-1 text-sm font-medium"
            >
              <Icon size={15} className="mt-0.5 shrink-0 text-content-dimmed" aria-hidden="true" />
              <span className="min-w-0 break-words">{item.name}</span>
            </BlackLink>
          </li>
        ))}
      </ul>
    </div>
  );
}
