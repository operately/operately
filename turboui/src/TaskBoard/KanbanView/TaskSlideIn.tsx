import React from "react";
import { SlideIn } from "../../SlideIn";
import { TaskPage, TaskContent } from "../../TaskPage";
import { useWindowSizeBiggerOrEqualTo } from "../../utils/useWindowSizeBreakpoint";

interface TaskSlideInProps {
  isOpen: boolean;
  onClose: () => void;
  fallback?: React.ReactNode;
  taskPageProps: TaskPage.ContentProps | null;
}

export function TaskSlideIn({ isOpen, onClose, taskPageProps, fallback }: TaskSlideInProps) {
  const [isDeleteModalOpen, setIsDeleteModalOpen] = React.useState(false);
  const [isMoveModalOpen, setIsMoveModalOpen] = React.useState(false);
  const isLargeScreen = useWindowSizeBiggerOrEqualTo("sm");

  React.useEffect(() => {
    setIsDeleteModalOpen(false);
    setIsMoveModalOpen(false);
  }, [isOpen]);

  if (!taskPageProps && !fallback) return null;

  const state: TaskPage.ContentState | null = taskPageProps && {
    ...taskPageProps,
    isDeleteModalOpen,
    openDeleteModal: () => setIsDeleteModalOpen(true),
    closeDeleteModal: () => setIsDeleteModalOpen(false),
    isMoveModalOpen,
    openMoveModal: () => setIsMoveModalOpen(true),
    closeMoveModal: () => setIsMoveModalOpen(false),
    useMinimalistDelete: true,
  };

  return (
    <SlideIn isOpen={isOpen} onClose={onClose} width={isLargeScreen ? "70%" : "100%"} testId="task-slide-in">
      <div className="px-6 pb-20 pt-4">{state ? <TaskContent {...state} /> : fallback}</div>
    </SlideIn>
  );
}
