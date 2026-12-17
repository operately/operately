import React from "react";
import { useTranslation } from "react-i18next";
import { AvatarWithName } from "../Avatar";
import { DateField } from "../DateField";
import { IconPencil, IconUserPlus } from "../icons";
import { PersonField } from "../PersonField";
import { useAsyncSearch } from "../utils/useAsyncSearch";
import type { WorkMapV2Item } from "./filterWorkMap";

type WorkMapRole = "champion" | "reviewer";

export interface ItemEditing {
  canEditDueDate: (id: string) => boolean;
  canEditPeople: (id: string) => boolean;
  searchPeople: (item: WorkMapV2Item, query: string) => Promise<PersonField.Person[]>;
  saveDueDate: (item: WorkMapV2Item, date: DateField.ContextualDate | null) => Promise<void>;
  savePerson: (item: WorkMapV2Item, role: WorkMapRole, person: PersonField.Person | null) => Promise<void>;
}

export function DueDateEditor({
  item,
  date,
  editing,
  children,
}: React.PropsWithChildren<{ item: WorkMapV2Item; date: DateField.ContextualDate | null; editing: ItemEditing }>) {
  const { t } = useTranslation();
  const [saving, setSaving] = React.useState(false);

  async function save(next: DateField.ContextualDate | null) {
    if (saving || (date?.dateType === next?.dateType && date?.date.getTime() === next?.date.getTime())) return;
    setSaving(true);
    try {
      await editing.saveDueDate(item, next);
    } finally {
      setSaving(false);
    }
  }

  return (
    <DateField
      date={date}
      onDateSelect={save}
      readonly={saving}
      testId={`due-date-${item.id}`}
      trigger={editTrigger(
        <>
          <span className="sr-only">{date ? t("Due date") : t("Set due date")} </span>
          {children}
        </>,
      )}
    />
  );
}

export function MapPerson({
  person,
  link,
  closed,
}: {
  person: NonNullable<WorkMapV2Item["owner"]>;
  link?: string;
  closed: boolean;
}) {
  return (
    <div title={person.fullName} className="min-w-0 [&>div>div:last-child]:min-w-0">
      <AvatarWithName
        person={person}
        link={link}
        size="tiny"
        nameFormat="short"
        className={`truncate !text-[13px] ${closed ? "text-content-dimmed" : "text-content-base"}`}
      />
    </div>
  );
}

export function PersonEditor({
  item,
  role,
  editing,
}: {
  item: WorkMapV2Item;
  role: WorkMapRole;
  editing: ItemEditing;
}) {
  const { t } = useTranslation();
  const [open, setOpen] = React.useState(false);
  const [query, setQuery] = React.useState("");
  const [saving, setSaving] = React.useState(false);
  const { searchPeople } = editing;
  const search = React.useCallback(({ query }: { query: string }) => searchPeople(item, query), [item, searchPeople]);
  const people = useAsyncSearch(search, query, open);
  const assignment = role === "reviewer" ? item.reviewer : item.owner;
  const path = role === "reviewer" ? item.reviewerPath : item.ownerPath;
  const person = assignment ? { ...assignment, profileLink: path ?? undefined } : null;
  const roleLabel = role === "champion" ? t("Champion") : t("Reviewer");
  const trigger = editTrigger(
    person ? (
      <MapPerson person={person} closed={item.state === "closed"} />
    ) : role === "reviewer" ? (
      <span className="flex items-center gap-1.5 text-[13px] text-content-dimmed">
        <IconUserPlus size={16} className="shrink-0" />
        {t("Assign reviewer")}
      </span>
    ) : (
      "—"
    ),
    person ? `${roleLabel} ${person.fullName}` : role === "reviewer" ? t("Assign reviewer") : t("Set champion"),
  );

  async function save(next: PersonField.Person | null) {
    setSaving(true);
    try {
      await editing.savePerson(item, role, next);
    } finally {
      setSaving(false);
    }
  }

  return (
    <PersonField
      size="small"
      showTitle={false}
      testId={`${role}-${item.id}`}
      person={person}
      trigger={trigger}
      picker={{
        title: role === "reviewer" ? t("Reviewer · {{name}}", { name: item.name }) : t("Champion"),
        placeholder: t("Find a person…"),
        removeLabel: role === "reviewer" ? t("Remove reviewer") : t("Remove"),
      }}
      emptyStateMessage={t("Assign reviewer")}
      searchData={{ people, onSearch: async (value) => setQuery(value) }}
      setPerson={save}
      readonly={saving}
      onOpenChange={(open) => {
        setOpen(open);
        if (!open) setQuery("");
      }}
    />
  );
}

function editTrigger(value: React.ReactNode, accessibleName?: string): NonNullable<PersonField.Props["trigger"]> {
  return {
    "aria-label": accessibleName,
    className: "group/edit relative block max-w-full rounded text-left focus-visible:outline-2 focus-visible:outline-brand-1",
    children: (
      <>
        {value}
        <IconPencil
          size={12}
          aria-hidden
          className="pointer-events-none invisible absolute start-full top-1/2 -mt-0.5 ms-1 -translate-y-1/2 text-content-subtle group-hover/edit:visible group-focus-visible/edit:visible"
        />
      </>
    ),
  };
}
