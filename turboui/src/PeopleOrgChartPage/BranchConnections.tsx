import React from "react";
import classNames from "../utils/classnames";

type ReportAnchor = { id: string; x: number; y: number };
type BranchLayout = { sourceX: number; stacked: boolean; anchors: ReportAnchor[] };

const mobileStemX = 14;
const mobileBend = 18;

export function BranchConnections({
  reportList,
  reportIds,
  highlightedIds,
}: {
  reportList: React.RefObject<HTMLUListElement>;
  reportIds: string[];
  highlightedIds: ReadonlySet<string>;
}) {
  const [layout, setLayout] = React.useState<BranchLayout>();

  React.useLayoutEffect(() => {
    const list = reportList.current;
    if (!list) return;

    const cards = Array.from(list.children, (report) => report.firstElementChild);
    const measure = () => {
      const bounds = list.getBoundingClientRect();
      if (!bounds.width) return;

      const stacked = window.getComputedStyle(list).display !== "flex";
      const anchors = reportIds.flatMap((id, index) => {
        const card = cards[index];
        if (!card) return [];

        const rect = card.getBoundingClientRect();
        const bodyHeight = card.firstElementChild?.getBoundingClientRect().height ?? rect.height;
        return [
          {
            id,
            x: rect.left - bounds.left + (stacked ? 0 : rect.width / 2),
            y: rect.top - bounds.top + (stacked ? bodyHeight / 2 : 0),
          },
        ];
      });
      setLayout({ sourceX: stacked ? mobileStemX : bounds.width / 2, stacked, anchors });
    };

    measure();
    if (typeof ResizeObserver === "undefined") {
      window.addEventListener("resize", measure);
      return () => window.removeEventListener("resize", measure);
    }

    const observer = new ResizeObserver(measure);
    observer.observe(list);
    cards.forEach((card) => {
      if (card) observer.observe(card);
    });
    return () => observer.disconnect();
  }, [reportList, reportIds]);

  const lastAnchor = layout?.anchors[layout.anchors.length - 1];
  if (!layout || !lastAnchor) return null;

  const { sourceX, stacked, anchors } = layout;
  const highlightedAnchor = stacked ? anchors.find(({ id }) => highlightedIds.has(id)) : undefined;

  return (
    <svg
      aria-hidden="true"
      className="pointer-events-none absolute inset-0 h-full w-full overflow-visible"
      fill="none"
      strokeWidth={2}
      strokeLinecap="round"
    >
      {stacked && (
        <path
          className="org-chart-connector stroke-current text-content-dimmed opacity-40"
          d={`M ${sourceX} 0 V ${lastAnchor.y - mobileBend}`}
          pathLength={1}
        />
      )}
      {highlightedAnchor && (
        <path className="stroke-current text-brand-1" d={`M ${sourceX} 0 V ${highlightedAnchor.y - mobileBend}`} />
      )}
      {anchors.map((anchor) => (
        <g
          key={anchor.id}
          className={classNames(
            "motion-safe:transition-[color,opacity]",
            highlightedIds.has(anchor.id) ? "text-brand-1" : "text-content-dimmed opacity-40",
          )}
        >
          <path
            className="org-chart-connector stroke-current"
            d={connectorPath(sourceX, anchor, stacked)}
            pathLength={1}
          />
          <circle
            className="org-chart-connector-end fill-surface-base stroke-current"
            cx={anchor.x}
            cy={anchor.y}
            r={2}
            strokeWidth={1}
          />
        </g>
      ))}
    </svg>
  );
}

function connectorPath(sourceX: number, { x, y }: ReportAnchor, stacked: boolean) {
  if (stacked) {
    return `M ${sourceX} ${y - mobileBend} Q ${sourceX} ${y}, ${x} ${y}`;
  }

  const bend = y * 0.58;
  return `M ${sourceX} 0 C ${sourceX} ${bend}, ${x} ${y - bend}, ${x} ${y}`;
}
