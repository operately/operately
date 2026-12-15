import { tn } from "../i18n";
import { Trans } from "../Translate";
import { useTranslation } from "react-i18next";
import * as Popover from "@radix-ui/react-popover";
import * as React from "react";

import { DateField } from "../DateField";
import FormattedTime, { type FormattedTimePreferences } from "../FormattedTime";
import { IconChevronDown, IconChevronRight, IconCircleX, IconExternalLink, IconFlag, IconSearch } from "../icons";
import { DivLink } from "../Link";
import classNames from "../utils/classnames";
import { createTestId, TestableElement } from "../TestableElement";

export interface Milestone {
  id: string;
  name: string;
  title?: string;
  dueDate?: DateField.ContextualDate | null;
  status?: string;
  hasDescription?: boolean;
  hasComments?: boolean;
  commentCount?: number;
  projectLink?: string;
  link?: string;
}

interface DialogMenuOptionProps {
  icon: React.ComponentType<{ size?: string | number; [key: string]: any }>;
  label: string;
  linkTo?: string;
  onClick?: () => void;
  testId?: string;
}

export interface MilestoneFieldProps extends TestableElement {
  milestone: Milestone | null;
  setMilestone: (milestone: Milestone | null) => void;

  isOpen?: boolean;
  readonly?: boolean;
  wrapName?: boolean;
  variant?: "inline" | "form-field";
  emptyStateMessage?: string;
  emptyStateReadOnlyMessage?: string;
  milestones: Milestone[];
  onSearch: (query: string) => Promise<void>;
  extraDialogMenuOptions?: DialogMenuOptionProps[];
  formattedTimePreferences?: FormattedTimePreferences;
  className?: string;
}

export interface State {
  isOpen: boolean;
  setIsOpen: (isOpen: boolean) => void;

  dialogMode: "menu" | "search";
  setDialogMode: (mode: "menu" | "search") => void;

  milestone: Milestone | null;
  setMilestone: (milestone: Milestone | null) => void;

  readonly: boolean;
  wrapName: boolean;
  variant: "inline" | "form-field";
  emptyStateMessage: string;
  emptyStateReadOnlyMessage: string;
  extraDialogMenuOptions: DialogMenuOptionProps[];

  searchQuery: string;
  setSearchQuery: (query: string) => void;
  milestones: Milestone[];

  testId: string;
  formattedTimePreferences?: FormattedTimePreferences;
  className?: string;
}

export function MilestoneField(props: MilestoneFieldProps) {
  const state = useState(props);

  return (
    <Popover.Root open={state.isOpen} onOpenChange={state.setIsOpen}>
      <Trigger state={state} />
      <Dialog state={state} />
    </Popover.Root>
  );
}

export function useState(props: MilestoneFieldProps): State {
  const { t } = useTranslation();
  const [isOpen, changeOpen] = React.useState(!!props.isOpen);
  const [dialogMode, setDialogMode] = React.useState<"menu" | "search">("menu");

  const [searchQuery, setSearchQuery] = React.useState("");

  const readonly = props.readonly ?? false;
  const emptyStateMessage = props.emptyStateMessage ?? t("Select milestone");
  const emptyStateReadOnlyMessage = props.emptyStateReadOnlyMessage ?? t("No milestone");
  const extraDialogMenuOptions = props.extraDialogMenuOptions ?? [];

  React.useEffect(() => {
    if (!isOpen) {
      setDialogMode(props.milestone ? "menu" : "search");
      setSearchQuery(""); // Clear search query when dialog closes
    }
  }, [isOpen, props.milestone]);

  React.useEffect(() => {
    if (!isOpen) return; // Don't search when dialog is closed

    // Debounce search by 300ms to avoid excessive API calls while typing
    const timerId = setTimeout(() => {
      props.onSearch(searchQuery);
    }, 300);

    return () => {
      clearTimeout(timerId);
    };
  }, [searchQuery, isOpen, props.onSearch]);

  const setIsOpen = (open: boolean) => {
    if (readonly) {
      changeOpen(false);
    } else {
      changeOpen(open);
    }
  };

  return {
    milestone: props.milestone,
    setMilestone: props.setMilestone,

    isOpen,
    setIsOpen,
    dialogMode,
    setDialogMode,
    readonly,
    wrapName: props.wrapName ?? false,
    variant: props.variant ?? "inline",
    emptyStateMessage,
    emptyStateReadOnlyMessage,
    extraDialogMenuOptions,
    searchQuery,
    setSearchQuery,
    milestones: props.milestones,

    testId: props.testId || "milestone-field",
    formattedTimePreferences: props.formattedTimePreferences,
    className: props.className,
  };
}

function Trigger({ state }: { state: State }) {
  const isFormField = state.variant === "form-field";
  const triggerClass = classNames(
    "flex items-center gap-2 truncate text-left w-full",
    isFormField
      ? "rounded-lg border border-surface-outline bg-surface-base px-2 py-1.5"
      : !state.readonly &&
          "focus:outline-none focus:ring-2 focus:ring-primary-base hover:bg-surface-dimmed px-1.5 py-1 -my-1 -mx-1.5 rounded",
    isFormField && !state.readonly && "focus:outline-none focus:ring-2 focus:ring-primary-base",
    !state.readonly && "cursor-pointer",
    state.readonly && "cursor-default",
    !isFormField && state.isOpen && "bg-surface-dimmed",
    state.className,
  );

  if (state.milestone) {
    return (
      <Popover.Trigger
        className={triggerClass}
        onKeyDown={(e) => {
          if (e.key === "Enter" && !state.readonly) {
            e.preventDefault();
            state.setIsOpen(true);
          }
        }}
      >
        <div className="flex items-start gap-1.5 min-w-0" data-test-id={state.testId}>
          <IconFlag size={18} className="text-blue-500 shrink-0 mt-0.5" />
          <div className="min-w-0">
            <div
              className={classNames(
                "text-sm font-medium",
                state.wrapName ? "whitespace-normal [overflow-wrap:anywhere]" : "truncate",
              )}
            >
              {state.milestone.name || state.milestone.title}
            </div>
            {state.milestone.dueDate?.date && state.formattedTimePreferences && (
              <div className="text-xs text-content-dimmed">
                <Trans
                  i18nKey="Due <date/>"
                  components={{
                    date: (
                      <FormattedTime
                        {...state.formattedTimePreferences}
                        time={state.milestone.dueDate.date}
                        format="short-date"
                      />
                    ),
                  }}
                />
              </div>
            )}
          </div>
        </div>
      </Popover.Trigger>
    );
  } else {
    return (
      <Popover.Trigger
        className={triggerClass}
        onKeyDown={(e) => {
          if (e.key === "Enter" && !state.readonly) {
            e.preventDefault();
            state.setIsOpen(true);
          }
        }}
      >
        <div className="flex items-center gap-1.5 min-w-0" data-test-id={state.testId}>
          <div className="truncate min-w-0">
            <div className="text-sm font-medium text-content-dimmed">
              {state.readonly ? state.emptyStateReadOnlyMessage : state.emptyStateMessage}
            </div>
          </div>
        </div>
      </Popover.Trigger>
    );
  }
}

function Dialog({ state }: { state: State }) {
  if (state.readonly) return null;

  return (
    <Popover.Portal>
      <Popover.Content
        className="bg-surface-base shadow rounded border border-stroke-base p-0.5 z-[60]"
        style={{ width: 240 }}
        sideOffset={4}
        alignOffset={2}
        align="start"
        onKeyDown={(e) => {
          if (e.key === "Escape") {
            e.preventDefault();
            e.stopPropagation();
            state.setIsOpen(false);
          }
        }}
      >
        {state.dialogMode === "menu" && <DialogMenu state={state} />}
        {state.dialogMode === "search" && <DialogSearch state={state} />}
      </Popover.Content>
    </Popover.Portal>
  );
}

function DialogMenu({ state }: { state: State }) {
  const { t } = useTranslation();
  return (
    <div className="p-1">
      {state.milestone?.link && (
        <DialogMenuOption
          testId={createTestId(state.testId, "view-milestone")}
          icon={IconExternalLink}
          label={t("View milestone")}
          linkTo={state.milestone.link}
        />
      )}

      {state.milestone?.projectLink && (
        <DialogMenuOption
          testId={createTestId(state.testId, "view-in-project")}
          icon={IconExternalLink}
          label={t("View in project")}
          linkTo={state.milestone.projectLink}
        />
      )}

      <DialogMenuOption
        testId={createTestId(state.testId, "change-milestone")}
        icon={IconSearch}
        label={t("Choose different milestone")}
        onClick={() => {
          state.setSearchQuery(""); // Clear any previous search
          state.setDialogMode("search");
        }}
      />

      {state.extraDialogMenuOptions.map((option, index) => (
        <DialogMenuOption
          key={index}
          icon={option.icon}
          label={option.label}
          onClick={() => {
            option.onClick && option.onClick();
            state.setIsOpen(false);
          }}
          linkTo={option.linkTo}
          testId={option.testId}
        />
      ))}

      <DialogMenuOption
        testId={createTestId(state.testId, "clear-milestone")}
        icon={IconCircleX}
        label={t("Clear milestone")}
        onClick={() => {
          state.setMilestone(null);
          state.setIsOpen(false);
        }}
      />
    </div>
  );
}

function DialogMenuOption({ icon, label, linkTo, onClick, testId }: DialogMenuOptionProps) {
  const wrapperClass = "flex items-center gap-2 px-1 py-1 rounded hover:bg-surface-dimmed cursor-pointer";
  const Icon = icon;

  const content = (
    <div className="flex items-center text-sm gap-2">
      <Icon size={14} />
      {label}
    </div>
  );

  if (linkTo) {
    return <DivLink className={wrapperClass} to={linkTo} children={content} testId={testId} />;
  } else if (onClick) {
    return <div className={wrapperClass} onClick={onClick} children={content} data-test-id={testId} />;
  } else {
    throw new Error("Either linkTo or onClick must be provided");
  }
}

function DialogSearch({ state }: { state: State }) {
  const { t } = useTranslation();
  const [selectedIndex, setSelectedIndex] = React.useState(0);
  const [showCompletedMilestones, setShowCompletedMilestones] = React.useState(false);
  const itemRefs = React.useRef<(HTMLDivElement | null)[]>([]);
  const { activeMilestones, completedMilestones } = groupMilestonesByCompletion(state.milestones);
  const visibleMilestones = showCompletedMilestones ? [...activeMilestones, ...completedMilestones] : activeMilestones;

  // Reset selected index when search results change
  React.useEffect(() => {
    setSelectedIndex(0);
  }, [state.milestones]);

  // Scroll selected item into view
  React.useEffect(() => {
    const selectedItem = itemRefs.current[selectedIndex];
    if (selectedItem) {
      selectedItem.scrollIntoView({ block: "nearest", behavior: "smooth" });
    }
  }, [selectedIndex]);

  const handleKeyDown = (e: React.KeyboardEvent<HTMLInputElement>) => {
    const totalOptions = visibleMilestones.length;

    switch (e.key) {
      case "ArrowDown":
        e.preventDefault();
        setSelectedIndex((prev) => (prev < totalOptions - 1 ? prev + 1 : prev));
        break;
      case "ArrowUp":
        e.preventDefault();
        setSelectedIndex((prev) => (prev > 0 ? prev - 1 : prev));
        break;
      case "Enter":
        e.preventDefault();
        const selectedMilestone = visibleMilestones[selectedIndex];
        if (selectedMilestone) {
          state.setMilestone(selectedMilestone);
          state.setSearchQuery(""); // Clear search query
          state.setIsOpen(false);
        }
        break;
      case "Escape":
        e.preventDefault();
        e.stopPropagation();
        state.setIsOpen(false);
        break;
    }
  };

  const renderMilestone = (milestone: Milestone, index: number) => (
    <div
      key={milestone.id}
      ref={(el) => (itemRefs.current[index] = el)}
      className={classNames(
        "flex items-center gap-2 px-1.5 py-1 rounded cursor-pointer",
        milestone.status === "done" && "text-content-dimmed",
        {
          "bg-surface-dimmed": index === selectedIndex,
          "hover:bg-surface-dimmed": index !== selectedIndex,
        },
      )}
      onClick={() => {
        state.setMilestone(milestone);
        state.setSearchQuery(""); // Clear search query
        state.setIsOpen(false);
      }}
      onMouseEnter={() => setSelectedIndex(index)}
      data-test-id={createTestId(state.testId, "search-result", milestone.name)}
    >
      <div className="flex items-start gap-1.5 truncate">
        <IconFlag size={18} className="text-blue-500 shrink-0 mt-0.5" />
        <div className="truncate">
          <div className="text-sm truncate">{milestone.name || milestone.title}</div>
          {milestone.dueDate?.date && state.formattedTimePreferences && (
            <div className="text-xs text-content-dimmed">
              <Trans
                i18nKey="Due <date/>"
                components={{
                  date: (
                    <FormattedTime
                      {...state.formattedTimePreferences}
                      time={milestone.dueDate.date}
                      format="short-date"
                    />
                  ),
                }}
              />
            </div>
          )}
        </div>
      </div>
    </div>
  );

  return (
    <div className="p-1">
      <div className="p-1 pb-0.5">
        <input
          className="w-full border border-surface-outline rounded-lg px-2 py-1.5 text-sm focus:outline-none focus:ring-2 focus:ring-primary-base bg-surface-base text-content-base"
          placeholder={t("Find or create milestone...")}
          value={state.searchQuery}
          autoFocus
          onChange={(e) => state.setSearchQuery(e.target.value)}
          onKeyDown={handleKeyDown}
        />
      </div>

      <div className="overflow-y-auto pt-0.5 pb-0.5" style={{ maxHeight: 210 }}>
        {activeMilestones.map(renderMilestone)}

        {completedMilestones.length > 0 && (
          <button
            type="button"
            className="flex w-full items-center gap-1.5 rounded px-1.5 py-1.5 text-xs font-medium text-content-dimmed hover:bg-surface-dimmed hover:text-content-base"
            aria-expanded={showCompletedMilestones}
            onClick={() => {
              setShowCompletedMilestones((isVisible) => !isVisible);
              setSelectedIndex(0);
            }}
            data-test-id={createTestId(state.testId, "completed-milestones-toggle")}
          >
            {showCompletedMilestones ? <IconChevronDown size={14} /> : <IconChevronRight size={14} />}
            <span>{tn("1 completed milestone", "{{count}} completed milestones", completedMilestones.length)}</span>
          </button>
        )}

        {showCompletedMilestones &&
          completedMilestones.map((milestone, index) => renderMilestone(milestone, activeMilestones.length + index))}

        {state.milestones.length === 0 && state.searchQuery && (
          <div className="px-1.5 py-2 text-sm text-content-dimmed text-center">{t("No milestones found")}</div>
        )}
      </div>
    </div>
  );
}

function groupMilestonesByCompletion(milestones: Milestone[]) {
  const activeMilestones: Milestone[] = [];
  const completedMilestones: Milestone[] = [];

  milestones.forEach((milestone) => {
    if (milestone.status === "done") {
      completedMilestones.push(milestone);
    } else {
      activeMilestones.push(milestone);
    }
  });

  return { activeMilestones, completedMilestones };
}
