import React from "react";
import { useTranslation } from "react-i18next";
import type { Person } from "../ApiTypes";
import { Avatar } from "../Avatar";
import { UnstyledButton } from "../Button/UnstalyedButton";
import { CopyToClipboard } from "../CopyToClipboard";
import { PageNew } from "../Page";
import RichContent, { isContentEmpty, parseContent } from "../RichContent";
import type { MentionedPersonLookupFn } from "../RichEditor/useEditor";
import { SlideIn } from "../SlideIn";
import { Tabs, useTabs } from "../Tabs";
import { IconChevronRight, IconLink, IconSitemap, IconUsers } from "../icons";

import { matchesPerson, PeopleSearch } from "./PeopleSearch";

export namespace PeoplePage {
  export interface Props {
    title: string;
    people: Person[];
    preview?: {
      person: Person | undefined;
      onChange: (person: Person | undefined) => void;
      getLink: (person: Person) => string;
    };
    mentionedPersonLookup?: MentionedPersonLookupFn;
    renderContactDetails?: (id: string) => React.ReactNode;
    renderPreviewContext?: (person: Person, onColleagueSelect: (colleague: Person) => void) => React.ReactNode;
    renderOrgChart?: (onPersonSelect: (person: Person) => void) => React.ReactNode;
  }
}

export function PeoplePage(props: PeoplePage.Props) {
  const [localPerson, setLocalPerson] = React.useState<Person>();
  const selectedPerson = props.preview ? props.preview.person : localPerson;
  const changePreview = props.preview?.onChange ?? setLocalPerson;
  const closePreview = React.useCallback(() => changePreview(undefined), [changePreview]);
  const [lastPerson, setLastPerson] = React.useState(selectedPerson);
  // Keep the previous person mounted so the sidebar can animate closed.
  if (selectedPerson && selectedPerson !== lastPerson) setLastPerson(selectedPerson);
  const previewPerson = selectedPerson ?? lastPerson;

  return (
    <PageNew title={props.title} size="fullwidth" testId="people-page" fillHeight>
      <header className="flex min-h-[78px] shrink-0 items-center justify-between gap-4 px-4 sm:px-7">
        <h1 className="min-w-0 break-words text-2xl font-semibold leading-tight tracking-tight">{props.title}</h1>
      </header>

      {props.renderOrgChart ? (
        <PeopleViews
          people={props.people}
          orgChart={props.renderOrgChart(changePreview)}
          onPersonSelect={changePreview}
        />
      ) : (
        <Directory people={props.people} onPersonSelect={changePreview} />
      )}
      {previewPerson && (
        <PersonPreview
          person={previewPerson}
          isOpen={Boolean(selectedPerson)}
          onClose={closePreview}
          onPersonSelect={changePreview}
          shareLink={props.preview?.getLink(previewPerson)}
          mentionedPersonLookup={props.mentionedPersonLookup}
          renderContactDetails={props.renderContactDetails}
          renderPreviewContext={props.renderPreviewContext}
        />
      )}
    </PageNew>
  );
}

interface DirectoryProps {
  people: Person[];
  onPersonSelect: (person: Person) => void;
}

function PeopleViews({ orgChart, ...directory }: DirectoryProps & { orgChart: React.ReactNode }) {
  const { t } = useTranslation();
  const tabs = useTabs("directory", [
    {
      id: "directory",
      label: t("Directory"),
      icon: <IconUsers size={14} />,
      testId: "directory",
    },
    { id: "org-chart", label: t("Org Chart"), icon: <IconSitemap size={14} />, testId: "org-chart" },
  ]);
  const active = tabs.active === "org-chart" ? "org-chart" : "directory";

  return (
    <>
      <div className="shrink-0">
        <Tabs tabs={{ ...tabs, active }} leftPaddingClassName="pl-2 sm:pl-7" />
      </div>
      {active === "org-chart" ? orgChart : <Directory {...directory} />}
    </>
  );
}

function Directory({ people, onPersonSelect }: DirectoryProps) {
  const { t } = useTranslation();
  const [query, setQuery] = React.useState("");
  const results = people.filter((person) => matchesPerson(person, query));

  return (
    <div className="min-h-0 flex-1 overflow-y-auto">
      <section className="mx-auto w-full max-w-6xl px-4 py-6 sm:px-6 lg:px-8">
        <div className="mb-5 sm:mb-6">
          <PeopleSearch query={query} onChange={setQuery} />
        </div>

        {results.length === 0 ? (
          <div className="rounded-lg border border-surface-outline px-6 py-12 text-center text-sm text-content-dimmed">
            {t("No people found")}
          </div>
        ) : (
          <ul className="grid grid-cols-1 gap-3 sm:grid-cols-2 sm:gap-4 lg:grid-cols-3">
            {results.map((person) => (
              <li key={person.id} className="min-w-0">
                <UnstyledButton
                  onClick={() => onPersonSelect(person)}
                  ariaLabel={person.fullName}
                  testId={`person-${person.id}`}
                  className="group flex h-full min-h-24 w-full cursor-pointer items-center gap-3.5 rounded-xl border border-stroke-base bg-surface-base p-4 text-left shadow-sm transition-shadow hover:shadow-md focus-visible:ring-2 focus-visible:ring-brand-1 motion-reduce:transition-none sm:p-5"
                >
                  <Avatar person={person} size="xlarge" />
                  <span className="min-w-0 flex-1">
                    <span className="block break-words text-base font-semibold leading-tight">{person.fullName}</span>
                    {person.title && (
                      <span className="mt-1 block break-words text-sm leading-snug text-content-dimmed">
                        {person.title}
                      </span>
                    )}
                  </span>
                  <IconChevronRight
                    size={17}
                    className="shrink-0 text-content-dimmed transition-transform group-hover:translate-x-0.5"
                    aria-hidden="true"
                  />
                </UnstyledButton>
              </li>
            ))}
          </ul>
        )}
      </section>
    </div>
  );
}

function PersonPreview({
  person,
  isOpen,
  onClose,
  onPersonSelect,
  shareLink,
  mentionedPersonLookup,
  renderContactDetails,
  renderPreviewContext,
}: {
  person: Person;
  isOpen: boolean;
  onClose: () => void;
  onPersonSelect: (person: Person) => void;
  shareLink?: string;
  mentionedPersonLookup: PeoplePage.Props["mentionedPersonLookup"];
  renderContactDetails: PeoplePage.Props["renderContactDetails"];
  renderPreviewContext: PeoplePage.Props["renderPreviewContext"];
}) {
  const { t } = useTranslation();
  const headingRef = React.useRef<HTMLHeadingElement>(null);
  const description = parseContent(person.description);
  const hasDescription = !isContentEmpty(description);

  function selectColleague(colleague: Person) {
    headingRef.current?.focus();
    onPersonSelect(colleague);
  }

  return (
    <SlideIn
      isOpen={isOpen}
      onClose={onClose}
      title={person.fullName}
      trapFocus
      width="min(616px, 100vw)"
      contentClassName="border-l border-surface-outline motion-reduce:transition-none"
      testId="person-preview"
      closeButtonAccessory={
        shareLink && (
          <CopyToClipboard
            key={person.id}
            text={shareLink}
            size={18}
            icon={IconLink}
            ariaLabel={t("Copy link")}
            className="text-content-dimmed"
          />
        )
      }
    >
      <div className="flex flex-col gap-7 p-6 sm:p-8">
        <div className="flex items-center gap-4 pr-4">
          <Avatar person={person} size="xlarge" />
          <div className="min-w-0">
            <h2 ref={headingRef} tabIndex={-1} className="break-words text-xl font-semibold leading-tight">
              {person.fullName}
            </h2>
            {person.title && <p className="mt-1 break-words text-sm text-content-dimmed">{person.title}</p>}
          </div>
        </div>
        <section>
          <h3 className="mb-2 text-sm font-semibold">{t("About me")}</h3>
          {hasDescription ? (
            <RichContent
              key={person.id}
              content={description}
              className="text-sm leading-relaxed"
              taskList={{ canEdit: false }}
              mentionedPersonLookup={mentionedPersonLookup ?? (async () => null)}
            />
          ) : (
            <p className="text-sm text-content-dimmed">{t("No description provided.")}</p>
          )}
        </section>
        {renderContactDetails?.(person.id)}
        {renderPreviewContext?.(person, selectColleague)}
      </div>
    </SlideIn>
  );
}
