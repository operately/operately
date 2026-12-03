import { useLayoutEffect, useRef } from "react";
import { compareIds } from "../../utils/ids";
import type { KanbanBoardProps, TaskSlideInContext } from "../KanbanView/types";
import { useTaskSlideInSelection } from "./useTaskSlideInSelection";

export type BoardTaskSlideInProps = TaskSlideInContext &
  Pick<KanbanBoardProps, "canEdit" | "getTaskPageProps" | "onTaskArchiveChange">;

export function useBoardTaskSlideIn(props: BoardTaskSlideInProps, selectableTasks = props.tasks) {
  const { selectedTaskId, setSelectedTaskId } = useTaskSlideInSelection({
    tasks: selectableTasks,
    enabled: Boolean(props.getTaskPageProps),
  });
  const selectedId = useRef(selectedTaskId);
  useLayoutEffect(() => {
    selectedId.current = selectedTaskId;
    return () => {
      selectedId.current = null;
    };
  }, [selectedTaskId]);

  const task = selectedTaskId ? selectableTasks.find((task) => compareIds(task.id, selectedTaskId)) : undefined;
  const page = selectedTaskId ? props.getTaskPageProps(selectedTaskId, props) : null;
  const changeArchive = props.canEdit && page?.canEdit && props.onTaskArchiveChange;
  async function saveArchive(archived: boolean) {
    if (!task || !changeArchive) return;
    const saved = await changeArchive(task.id, archived);
    if (saved && compareIds(selectedId.current, task.id)) setSelectedTaskId(null);
  }

  return {
    selectedTaskId,
    setSelectedTaskId,
    taskPageProps: page && {
      ...page,
      // Archived boards still allow task notes. TaskContent locks the other fields.
      canEdit: page.canEdit && !task?.archivedAt && (props.canEdit || Boolean(page.boardArchived)),
      onArchive: changeArchive && !task?.archivedAt && task?.status?.closed ? () => saveArchive(true) : undefined,
      onRestore: changeArchive && task?.archivedAt ? () => saveArchive(false) : undefined,
    },
  };
}
