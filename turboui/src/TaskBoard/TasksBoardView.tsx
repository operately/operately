import React from "react";
import { TaskCalendar } from "../TaskCalendar";
import type { FormattedTimePreferences } from "../FormattedTime";
import { KanbanBoard } from "./KanbanView";
import type { KanbanBoardProps } from "./KanbanView/types";
import { TaskDisplayMenu } from "./components";
import { MilestoneViewSelector, type MilestoneViewSelectorMilestone } from "./components/MilestoneViewSelector";
import type { NewMilestonePayload } from "./types";
import type { TaskDisplayMode } from "./types";

export type TasksBoardViewProps = KanbanBoardProps & {
  formattedTimePreferences?: FormattedTimePreferences;
  displayMode: TaskDisplayMode;
  onDisplayModeChange: (mode: TaskDisplayMode) => void;
  selectedMilestone: MilestoneViewSelectorMilestone | null;
  onMilestoneFilterChange: (milestoneId: string | null) => void;
  canCreateMilestone: boolean;
  onCreateMilestone: (
    milestone: NewMilestonePayload,
  ) =>
    | void
    | { success?: boolean; milestone?: { id: string } }
    | Promise<void | { success?: boolean; milestone?: { id: string } }>;
  canManageStatuses: boolean;
  testId?: string;
};

export function TasksBoardView({
  formattedTimePreferences,
  displayMode,
  onDisplayModeChange,
  selectedMilestone,
  onMilestoneFilterChange,
  canCreateMilestone,
  onCreateMilestone,
  canManageStatuses,
  testId,
  milestones = [],
  statuses,
  onStatusesChange,
  ...kanbanProps
}: TasksBoardViewProps) {
  const selector = (
    <MilestoneViewSelector
      milestones={milestones}
      selectedMilestone={selectedMilestone}
      canCreateMilestone={canCreateMilestone}
      onChange={onMilestoneFilterChange}
      onCreateMilestone={onCreateMilestone}
    />
  );
  if (displayMode === "calendar" && formattedTimePreferences) {
    return (
      <div className="flex flex-1 flex-col min-h-0 overflow-hidden px-4">
        <div className="flex items-center justify-between border-b border-surface-outline py-3">
          {selector}
          <TaskDisplayMenu calendarEnabled mode={displayMode} onChange={onDisplayModeChange} />
        </div>
        <TaskCalendar
          {...kanbanProps}
          statuses={statuses}
          milestones={milestones}
          milestone={milestones.find((m) => m.id === selectedMilestone?.id)}
          formattedTimePreferences={formattedTimePreferences}
        />
      </div>
    );
  }
  return (
    <div className="flex flex-1 flex-col overflow-hidden" data-test-id={testId}>
      <KanbanBoard
        {...kanbanProps}
        milestones={milestones}
        statuses={statuses}
        onStatusesChange={canManageStatuses ? onStatusesChange : undefined}
        unstyled
        toolbarLeading={selector}
        toolbarActions={({ closedStatuses, columnColors, archiveView }) => (
          <TaskDisplayMenu
            calendarEnabled={Boolean(formattedTimePreferences)}
            mode={displayMode}
            onChange={onDisplayModeChange}
            closedStatuses={closedStatuses}
            columnColors={columnColors}
            archiveView={archiveView}
          />
        )}
      />
    </div>
  );
}
