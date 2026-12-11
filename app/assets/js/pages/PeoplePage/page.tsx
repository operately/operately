import React from "react";
import { useTranslation } from "react-i18next";
import { useSearchParams } from "react-router";
import type { Person } from "@/api";
import { PeopleOrgChartPage, PeoplePage } from "turboui";
import { compareIds, usePaths } from "@/routes/paths";
import { ProfileContactDetailsSection } from "@/models/people/ProfileContactDetailsSection";
import { parsePersonForTurboUi } from "@/models/people";
import { useOrgChart } from "../PeopleOrgChartPage/useOrgChart";
import { useLoadedData } from "./loader";
import { PersonPreviewContextSection } from "./PersonPreviewContextSection";

export function Page() {
  const { t } = useTranslation();
  const { company, people } = useLoadedData();
  const paths = usePaths();
  const [searchParams, setSearchParams] = useSearchParams();
  const chart = useOrgChart(people);
  const profileHref = (id: string) => paths.profilePath(id);
  const previewId = searchParams.get("person");
  const previewPerson = people.find((person) => compareIds(person.id, previewId));

  function changePreview(person: Person | undefined) {
    const nextParams = new URLSearchParams(searchParams);
    if (person) {
      nextParams.set("person", person.id);
    } else {
      nextParams.delete("person");
    }
    setSearchParams(nextParams, { replace: !person, preventScrollReset: true });
  }

  function getPreviewLink(person: Person) {
    const url = new URL(paths.peoplePath(), window.location.origin);
    url.searchParams.set("person", person.id);
    return url.href;
  }

  return (
    <PeoplePage
      title={t("{{company}} People", { company: company.name })}
      people={people}
      preview={{ person: previewPerson, onChange: changePreview, getLink: getPreviewLink }}
      mentionedPersonLookup={async (id) =>
        parsePersonForTurboUi(
          paths,
          people.find((person) => compareIds(person.id, id)),
        )
      }
      renderContactDetails={(id) => <ProfileContactDetailsSection personId={id} canEdit={false} compact />}
      renderPreviewContext={(person, onColleagueSelect) => (
        <PersonPreviewContextSection
          key={person.id}
          person={person}
          people={people}
          onColleagueSelect={onColleagueSelect}
        />
      )}
      renderOrgChart={(onPersonSelect) => (
        <PeopleOrgChartPage
          chart={chart}
          profileHref={profileHref}
          idsMatch={compareIds}
          onPersonSelect={onPersonSelect}
          embedded
        />
      )}
    />
  );
}
