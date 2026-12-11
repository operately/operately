import React from "react";
import { useTranslation } from "react-i18next";
import type { Person } from "../ApiTypes";
import { Input } from "../Forms/Input";
import { IconSearch } from "../icons";

export function PeopleSearch({ query, onChange }: { query: string; onChange: (query: string) => void }) {
  const { t } = useTranslation();

  return (
    <div className="relative w-full sm:max-w-80">
      <IconSearch
        aria-hidden="true"
        size={17}
        className="pointer-events-none absolute left-3 top-1/2 z-10 -translate-y-1/2 text-content-dimmed"
      />
      <Input
        type="search"
        aria-label={t("Search people")}
        placeholder={t("Search by name or title")}
        value={query}
        onChange={(event) => onChange(event.target.value)}
        className="min-h-10 pl-9 text-sm"
        testId="people-search"
      />
    </div>
  );
}

export function matchesPerson(person: Person, query: string) {
  const terms = query.toLocaleLowerCase().trim().split(/\s+/);
  const haystack = `${person.fullName} ${person.title ?? ""}`.toLocaleLowerCase();
  return terms.every((term) => haystack.includes(term));
}
