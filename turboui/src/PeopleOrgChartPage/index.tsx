import React from "react";
import { useTranslation } from "react-i18next";
import type { Person } from "../ApiTypes";
import { Avatar } from "../Avatar";
import { BlackLink } from "../Link";
import { UnstyledButton } from "../Button/UnstalyedButton";
import { IconChevronDown } from "../icons";
import { tn } from "../i18n";
import { Menu, MenuActionItem, MenuLinkItem } from "../Menu";
import classNames from "../utils/classnames";
import { BranchConnections } from "./BranchConnections";

export namespace PeopleOrgChartPage {
  export interface Node {
    person: Person;
    directReports: number;
    totalReports: number;
  }

  export interface Chart {
    root: Node[];
    nodes: Node[];
    expanded: string[];
    toggle: (id: string) => void;
  }

  export interface Props {
    chart: Chart;
    embedded?: boolean;
    onPersonSelect?: (person: Person) => void;
    profileHref: (id: string) => string;
    idsMatch: (a: string | null | undefined, b: string | null | undefined) => boolean;
  }
}

export function PeopleOrgChartPage(props: PeopleOrgChartPage.Props) {
  const { t } = useTranslation();
  const [hoveredId, setHoveredId] = React.useState<string>();
  const [focusedId, setFocusedId] = React.useState<string>();
  const interaction: ChartInteraction = {
    path: reportingPath(hoveredId ?? focusedId, props.chart.nodes, props.idsMatch),
    setHoveredId,
    setFocusedId,
  };
  const roots = sortNodes(props.chart.root);
  const reportingRoots = roots.filter((node) => node.totalReports > 0);
  const hasReportingTree = reportingRoots.length > 0;
  const mainRoots = hasReportingTree ? reportingRoots : roots;
  const unconnectedPeople = hasReportingTree ? roots.filter((node) => node.totalReports === 0) : [];

  return (
    <div className={props.embedded ? "flex min-h-0 min-w-0 flex-1 flex-col" : "mx-auto mt-8 max-w-7xl"}>
      {!props.embedded && <h1 className="mb-5 px-4 text-2xl font-semibold tracking-tight sm:px-7">{t("Org Chart")}</h1>}
      {unconnectedPeople.length > 0 && <UnconnectedPeopleMenu people={unconnectedPeople} {...props} />}
      <div
        role="region"
        aria-label={t("Org Chart")}
        tabIndex={0}
        className={classNames(
          "min-w-0 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-brand-1",
          props.embedded ? "min-h-0 flex-1 overflow-auto overscroll-contain" : "overflow-x-auto",
        )}
      >
        {mainRoots.length === 0 ? (
          <p className="py-12 text-center text-sm text-content-dimmed">{t("No people found")}</p>
        ) : (
          <ul
            className={classNames(
              "flex flex-col gap-8 px-4 pb-8 pt-5 sm:px-7 sm:pt-7",
              hasReportingTree ? "lg:w-max lg:min-w-full lg:gap-12" : "lg:flex-row lg:flex-wrap lg:justify-center",
            )}
          >
            {mainRoots.map((node, index) => (
              <li key={node.person.id}>
                <OrgChartBranch
                  node={node}
                  {...props}
                  interaction={interaction}
                  lead={hasReportingTree && index === 0}
                />
              </li>
            ))}
          </ul>
        )}
      </div>
    </div>
  );
}

function UnconnectedPeopleMenu({
  people,
  onPersonSelect,
  profileHref,
}: Pick<PeopleOrgChartPage.Props, "onPersonSelect" | "profileHref"> & { people: PeopleOrgChartPage.Node[] }) {
  return (
    <div className="shrink-0 px-4 pt-3 sm:px-7">
      <Menu
        align="start"
        triggerClassName="-ml-1.5 max-w-full text-left hover:underline underline-offset-2 [&>svg]:shrink-0"
        triggerLabel={tn(
          "{{count}} person is not shown because they have no reporting connections in the company.",
          "{{count}} people are not shown because they have no reporting connections in the company.",
          people.length,
        )}
        testId="unconnected-people"
      >
        {people.map(({ person }) => {
          const label = (
            <span className="flex items-center gap-2">
              <span className="shrink-0" aria-hidden="true">
                <Avatar person={person} size={24} />
              </span>
              <span className="min-w-0 break-words">{person.fullName}</span>
            </span>
          );

          return onPersonSelect ? (
            <MenuActionItem key={person.id} onClick={() => onPersonSelect(person)}>
              {label}
            </MenuActionItem>
          ) : (
            <MenuLinkItem key={person.id} to={profileHref(person.id)}>
              {label}
            </MenuLinkItem>
          );
        })}
      </Menu>
    </div>
  );
}

interface ChartInteraction {
  path: ReadonlySet<string>;
  setHoveredId: (id: string | undefined) => void;
  setFocusedId: (id: string | undefined) => void;
}

type BranchProps = PeopleOrgChartPage.Props & {
  node: PeopleOrgChartPage.Node;
  interaction: ChartInteraction;
  lead?: boolean;
};

function OrgChartBranch({ node, lead, ...props }: BranchProps) {
  const reportList = React.useRef<HTMLUListElement>(null);
  const { chart, idsMatch } = props;
  const personId = node.person.id;
  const expanded = chart.expanded.includes(personId);
  const reports = React.useMemo(
    () => (expanded ? sortNodes(chart.nodes.filter((report) => idsMatch(report.person.manager?.id, personId))) : []),
    [chart.nodes, expanded, idsMatch, personId],
  );
  const reportIds = React.useMemo(() => reports.map((report) => report.person.id), [reports]);

  return (
    <>
      <PersonCard node={node} expanded={expanded} lead={lead} {...props} />
      {reports.length > 0 && (
        <div className="relative">
          <ul
            ref={reportList}
            className="space-y-6 pl-8 pt-6 lg:flex lg:justify-center lg:space-y-0 lg:pl-0 lg:pt-[72px]"
          >
            {reports.map((report) => (
              <li key={report.person.id} className="lg:px-3">
                <OrgChartBranch node={report} {...props} />
              </li>
            ))}
          </ul>
          <BranchConnections reportList={reportList} reportIds={reportIds} highlightedIds={props.interaction.path} />
        </div>
      )}
    </>
  );
}

function PersonCard({
  node,
  expanded,
  chart,
  profileHref,
  onPersonSelect,
  lead,
  interaction,
}: BranchProps & { expanded: boolean }) {
  const { t } = useTranslation();
  const { person, totalReports } = node;
  const cardBodyClass =
    "flex h-[92px] w-full items-center gap-3 rounded-xl px-3 text-left transition-colors hover:bg-surface-dimmed focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-brand-1 sm:px-4";
  const cardBody = (
    <>
      <span aria-hidden="true" className="flex shrink-0">
        <Avatar person={person} size={44} />
      </span>
      <span className="min-w-0 flex-1">
        <span className="block truncate text-sm font-semibold leading-tight">{person.fullName}</span>
        {person.title && (
          <span className="mt-1 line-clamp-2 text-xs leading-4 text-content-dimmed">{person.title}</span>
        )}
      </span>
    </>
  );

  return (
    <div
      className={classNames(
        "relative mx-auto rounded-xl border border-stroke-base bg-surface-base transition-colors hover:border-brand-1/40",
        lead ? "lg:w-[232px]" : "lg:w-52",
      )}
      onPointerEnter={(event) => {
        if (event.pointerType !== "touch") interaction.setHoveredId(person.id);
      }}
      onPointerLeave={() => interaction.setHoveredId(undefined)}
      onFocus={() => interaction.setFocusedId(person.id)}
      onBlur={(event) => {
        if (!event.currentTarget.contains(event.relatedTarget)) interaction.setFocusedId(undefined);
      }}
    >
      {onPersonSelect ? (
        <UnstyledButton
          ariaLabel={person.fullName}
          onClick={() => onPersonSelect(person)}
          className={classNames(cardBodyClass, "cursor-pointer")}
        >
          {cardBody}
        </UnstyledButton>
      ) : (
        <BlackLink
          aria-label={person.fullName}
          to={profileHref(person.id)}
          underline="never"
          disableColorHoverEffect
          className={cardBodyClass}
        >
          {cardBody}
        </BlackLink>
      )}

      {totalReports > 0 && (
        <UnstyledButton
          ariaLabel={
            expanded
              ? t("Collapse reports for {{name}}", { name: person.fullName })
              : tn("Expand 1 report for {{name}}", "Expand {{count}} reports for {{name}}", totalReports, {
                  name: person.fullName,
                })
          }
          aria-expanded={expanded}
          className={classNames(
            "absolute -bottom-3 left-1/2 z-10 flex min-h-6 -translate-x-1/2 cursor-pointer items-center gap-1 rounded-full border border-surface-outline bg-surface-base px-2 text-[11px] font-medium tabular-nums transition-colors hover:border-brand-1/50 hover:text-content-accent focus-visible:ring-2 focus-visible:ring-brand-1",
            expanded ? "text-content-accent" : "text-content-dimmed",
          )}
          onClick={() => chart.toggle(person.id)}
        >
          {totalReports}
          <IconChevronDown
            size={13}
            aria-hidden="true"
            className={classNames("motion-safe:transition-transform", { "rotate-180": expanded })}
          />
        </UnstyledButton>
      )}
    </div>
  );
}

function reportingPath(
  personId: string | undefined,
  nodes: PeopleOrgChartPage.Node[],
  idsMatch: PeopleOrgChartPage.Props["idsMatch"],
) {
  const path = new Set<string>();
  let currentId = personId;
  while (currentId) {
    const person = nodes.find((node) => idsMatch(node.person.id, currentId))?.person;
    if (!person || path.has(person.id)) break;
    path.add(person.id);
    currentId = person.manager?.id;
  }
  return path;
}

function sortNodes(nodes: PeopleOrgChartPage.Node[]) {
  return [...nodes].sort(
    (a, b) => b.totalReports - a.totalReports || a.person.fullName.localeCompare(b.person.fullName),
  );
}
