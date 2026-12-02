import React from "react";
import { useTranslation } from "react-i18next";
import { match } from "ts-pattern";
import WorkMap from "..";
import { differenceInCalendarDays } from "date-fns";
import { DateDisplay, DateField } from "../../../DateField";
import type { FormattedTimePreferences } from "../../../FormattedTime";
import { dateInTimezone } from "../../../utils/timezone";
import { SecondaryButton } from "../../../Button";
import {
  IconCalendarEvent,
  IconChevronDown,
  IconChevronRight,
  IconGoal,
  IconProject,
  IconSquare,
} from "../../../icons";
import { BlackLink, DimmedLink } from "../../../Link";
import { PrivacyIndicator } from "../../../PrivacyIndicator";
import type { ProjectTemplateSelection } from "../../../ProjectTemplateSelection";
import { SpaceField } from "../../../SpaceField";
import { Tooltip } from "../../../Tooltip";
import { createTestId } from "../../../TestableElement";
import classNames from "../../../utils/classnames";
import { useItemStatus } from "../../hooks/useItemStatus";
import { AddItemModal } from "../AddItemModal";

interface Props {
  formattedTimePreferences: FormattedTimePreferences;
  showTaskContext?: boolean;
  taskCheckbox?: React.ReactNode;
  reorderControls?: React.ReactNode;
  item: WorkMap.Item;
  level: number;
  showIndentation: boolean;
  expanded: boolean;
  setExpanded: React.Dispatch<React.SetStateAction<boolean>>;
  addingEnabled?: boolean;
  addItem?: WorkMap.AddNewItemFn;
  spaceSearch?: SpaceField.SearchSpaceFn;
  hideCompanyAccess?: boolean;
  projectTemplates?: ProjectTemplateSelection.Template[];
  onCreateProjectTemplate?: (spaceId: string) => void;
}

export function ItemNameCell({
  formattedTimePreferences,
  showTaskContext,
  taskCheckbox,
  reorderControls,
  item,
  level,
  expanded,
  setExpanded,
  showIndentation,
  addingEnabled,
  addItem,
  spaceSearch,
  hideCompanyAccess,
  projectTemplates,
  onCreateProjectTemplate,
}: Props) {
  return (
    <td
      className={classNames("py-2 px-2 md:px-4 relative", showTaskContext && "max-lg:isolate max-lg:h-11")}
      data-test-id={createTestId("work-item", item.name)}
    >
      <div className="flex items-center">
        {reorderControls}
        <Indentation level={level} showIndentation={showIndentation} />
        <ExpandButton item={item} expanded={expanded} setExpanded={setExpanded} showIndentation={showIndentation} />
        {taskCheckbox ?? <Icon item={item} hideTaskIconOnMobile={showTaskContext} />}
        <Name
          item={item}
          taskContext={
            showTaskContext &&
            item.type === "task" && <TaskContext item={item} preferences={formattedTimePreferences} />
          }
        />
        <PrivacyIndicatorWrapper item={item} />

        {addingEnabled && addItem && spaceSearch && (
          <AddButton
            item={item}
            addItem={addItem}
            spaceSearch={spaceSearch}
            hideCompanyAccess={hideCompanyAccess}
            projectTemplates={projectTemplates}
            onCreateProjectTemplate={onCreateProjectTemplate}
          />
        )}
      </div>
    </td>
  );
}

function Name({ item, taskContext }: { item: WorkMap.Item; taskContext?: React.ReactNode }) {
  const { isCompleted, isFailed, isPending } = useItemStatus(item.status);
  const isClosed = isCompleted || isFailed;

  const textStyle = classNames(
    "font-medium transition-colors",
    // The name cell is the entire mobile row. Its other controls sit above the stretched title link.
    taskContext ? "text-sm max-lg:after:absolute max-lg:after:inset-0" : "text-xs md:text-sm",
    {
      "text-content-dimmed dark:text-gray-400": isPending && !taskContext,
    },
    isClosed ? "text-content-dimmed dark:text-gray-400" : "text-content-base hover:text-link-hover",
  );

  // Determine the base text decoration style
  const textDecoration = isClosed ? "line-through" : "none";

  return (
    <div
      className={
        taskContext
          ? "flex min-w-0 flex-col items-start gap-y-0.5 [overflow-wrap:anywhere] lg:flex-row lg:flex-wrap lg:items-baseline lg:gap-x-2"
          : "flex items-center"
      }
    >
      <BlackLink
        to={item.itemPath || ""}
        className={textStyle}
        style={{
          textDecoration,
          textDecorationThickness: ".5px",
        }}
        onMouseOver={(e) => {
          // On hover, add underline while keeping line-through
          if (isClosed) {
            e.currentTarget.style.textDecoration = "underline line-through";
          } else {
            e.currentTarget.style.textDecoration = "underline";
          }
        }}
        onMouseOut={(e) => {
          // On mouse out, restore original decoration
          e.currentTarget.style.textDecoration = textDecoration;
        }}
      >
        {item.name}
      </BlackLink>
      {taskContext}
    </div>
  );
}

function TaskContext({ item, preferences }: { item: WorkMap.Item; preferences: FormattedTimePreferences }) {
  const parent = item.project ?? item.space;
  const path = item.project ? item.projectPath : item.spacePath;
  const due = item.timeframe?.endDate;
  if (!parent && !due) return null;

  return (
    <span className={classNames("max-w-full text-xs text-content-dimmed", !parent && "lg:hidden")}>
      {due && <TaskDueDate due={due} preferences={preferences} />}
      {parent && (
        <>
          <span
            aria-hidden="true"
            className={classNames("mr-1.5 lg:mr-2", due ? "ml-1.5 lg:ml-0" : "hidden lg:inline")}
          >
            ·
          </span>
          {path ? (
            <DimmedLink to={path} underline="hover" className="max-lg:relative max-lg:z-10">
              {parent.name}
            </DimmedLink>
          ) : (
            parent.name
          )}
        </>
      )}
    </span>
  );
}

function TaskDueDate({ due, preferences }: { due: DateField.ContextualDate; preferences: FormattedTimePreferences }) {
  const { t } = useTranslation();
  const daysUntilDue = differenceInCalendarDays(due.date, dateInTimezone(new Date(), preferences.timezone));
  const today = due.dateType === "day" && daysUntilDue === 0;
  const tomorrow = due.dateType === "day" && daysUntilDue === 1;
  let label: React.ReactNode = <DateDisplay date={due} />;
  if (today) label = t("Today");
  if (tomorrow) label = t("Tomorrow");

  return (
    <span
      className={classNames(
        "inline-flex items-baseline gap-1 whitespace-nowrap lg:hidden",
        today && "font-medium text-content-base",
        daysUntilDue < 0 && "text-content-error",
      )}
    >
      <IconCalendarEvent size={12} aria-hidden="true" className="shrink-0 self-center" />
      <span>
        <span className="sr-only">{t("Due date")} </span>
        {daysUntilDue < 0 && <>{t("Overdue")} · </>}
        {label}
      </span>
    </span>
  );
}

function Icon({ item, hideTaskIconOnMobile }: { item: WorkMap.Item; hideTaskIconOnMobile?: boolean }) {
  return match(item.type)
    .with("goal", () => <IconGoal size={20} className="mr-2" />)
    .with("project", () => <IconProject size={20} className="mr-2" />)
    .with("task", () => (
      <IconSquare
        size={16}
        className={classNames("mr-2 shrink-0 text-content-base", hideTaskIconOnMobile && "hidden sm:block")}
      />
    ))
    .run();
}

function Indentation(props: { level: number; showIndentation: boolean }) {
  const indentPadding = props.showIndentation ? props.level * 20 : 0;

  if (!props.showIndentation) return null;

  return <div style={{ width: `${indentPadding}px` }} className="flex-shrink-0" data-testid="indentation" />;
}

function ExpandButton({ item, expanded, setExpanded, showIndentation }) {
  const hasChildren = Boolean(item.children && item.children.length > 0);
  const testId = createTestId("chevron-icon", item.name);

  const handleExpandToggle = (e: React.MouseEvent): void => {
    e.stopPropagation();
    setExpanded(!expanded);
  };

  if (!showIndentation) return null;

  if (!hasChildren) return <div className="w-[16px] sm:w-[24px]"></div>;

  return (
    <button
      onClick={handleExpandToggle}
      className="mr-2 text-content-dimmed hover:text-content-base dark:text-gray-400 dark:hover:text-gray-300"
      data-test-id={testId}
    >
      {/* Use responsive size for chevron icons - smaller on mobile */}
      <div className="hidden sm:block">
        <ChevronIcon expanded={expanded} size={16} />
      </div>
      <div className="sm:hidden">
        <ChevronIcon expanded={expanded} size={12} />
      </div>
    </button>
  );
}

function ChevronIcon({ expanded, size }: { expanded: boolean; size: number }) {
  if (expanded) {
    return <IconChevronDown size={size} />;
  } else {
    return <IconChevronRight size={size} />;
  }
}

function PrivacyIndicatorWrapper({ item }: { item: WorkMap.Item }) {
  if (!item.privacy) return null;
  if (item.type === "task") return null;

  return (
    <PrivacyIndicator
      privacyLevel={item.privacy}
      resourceType={item.type}
      spaceName={item.space?.name || ""}
      iconSize={16}
      className="ml-2"
      testId="privacy-indicator"
    />
  );
}

function AddButton({
  item,
  addItem,
  spaceSearch,
  hideCompanyAccess,
  projectTemplates,
  onCreateProjectTemplate,
}: {
  item: WorkMap.Item;
  addItem: WorkMap.AddNewItemFn;
  spaceSearch: SpaceField.SearchSpaceFn;
  hideCompanyAccess?: boolean;
  projectTemplates?: ProjectTemplateSelection.Template[];
  onCreateProjectTemplate?: (spaceId: string) => void;
}) {
  const { t } = useTranslation();
  const [isOpen, setIsOpen] = React.useState(false);
  if (item.type !== "goal" || !item.space) return null;

  const disabled = !item.canAddChildren;
  const open = () => setIsOpen(true);
  const close = () => setIsOpen(false);

  return (
    <div className="-mt-[2px] ml-2 opacity-0 group-hover/row:opacity-100 focus-within:opacity-100 transition-opacity">
      <Tooltip
        content={t("You need Edit access to this space to add goals and projects.")}
        disabled={!disabled}
        size="sm"
      >
        <span tabIndex={disabled ? 0 : undefined}>
          <SecondaryButton size="xxs" onClick={open} testId="add-subitem" disabled={disabled}>
            {t("Add")}
          </SecondaryButton>
        </span>
      </Tooltip>

      <AddItemModal
        isOpen={isOpen}
        close={close}
        parentGoal={item}
        spaceSearch={spaceSearch}
        save={addItem}
        space={item.space}
        hideCompanyAccess={Boolean(hideCompanyAccess)}
        templates={projectTemplates}
        onCreateProjectTemplate={onCreateProjectTemplate}
      />
    </div>
  );
}
