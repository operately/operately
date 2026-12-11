import React from "react";
import { useQuery } from "@tanstack/react-query";
import { PersonPreviewContext } from "turboui";

import Api, { type Person, type WorkMapItem } from "@/api";
import { compareIds } from "@/routes/paths";

interface Props {
  person: Person;
  people: Person[];
  onColleagueSelect: (person: Person) => void;
}

export function PersonPreviewContextSection({ person, people, onColleagueSelect }: Props) {
  const work = useQuery(
    Api.companies.getFlatWorkMapQueryOptions({
      championId: person.id,
      contributorId: person.id,
      includeReviewer: true,
      includeTasks: true,
    }),
  );

  const manager = people.find((candidate) => compareIds(candidate.id, person.manager?.id)) ?? person.manager;

  return (
    <PersonPreviewContext
      manager={manager}
      reports={people.filter((report) => compareIds(report.manager?.id, person.id))}
      onColleagueSelect={onColleagueSelect}
      work={groupActiveWork(work.data?.workMap ?? [])}
      loading={work.isPending}
      retry={work.isError ? () => void work.refetch() : undefined}
    />
  );
}

function groupActiveWork(items: WorkMapItem[]): PersonPreviewContext.Work {
  const work: PersonPreviewContext.Work = { project: [], goal: [], task: [] };

  for (const item of items) {
    if (item.state !== "active") continue;
    work[item.type].push(item);
  }

  return work;
}
