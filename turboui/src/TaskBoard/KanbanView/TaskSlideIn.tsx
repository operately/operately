import React from "react";
import { SlideIn } from "../../SlideIn";
import { TaskPage, TaskContent } from "../../TaskPage";
import { useWindowSizeBiggerOrEqualTo } from "../../utils/useWindowSizeBreakpoint";

interface TaskSlideInFrameProps {
  isOpen: boolean;
  onClose: () => void;
  children: React.ReactNode;
}

interface TaskSlideInProps extends Omit<TaskSlideInFrameProps, "children"> {
  fallback?: React.ReactNode;
  taskPageProps: TaskPage.ContentProps | null;
}

export function TaskSlideIn({ isOpen, onClose, taskPageProps, fallback }: TaskSlideInProps) {
  if (!taskPageProps && !fallback) return null;

  return (
    <TaskSlideInFrame isOpen={isOpen} onClose={onClose}>
      {taskPageProps ? <TaskSlideInContent isOpen={isOpen} taskPageProps={taskPageProps} /> : fallback}
    </TaskSlideInFrame>
  );
}

export function TaskSlideInFrame({ isOpen, onClose, children }: TaskSlideInFrameProps) {
  const isLargeScreen = useWindowSizeBiggerOrEqualTo("sm");

  return (
    <SlideIn isOpen={isOpen} onClose={onClose} width={isLargeScreen ? "70%" : "100%"} testId="task-slide-in">
      <div className="px-6 pb-20 pt-4">{children}</div>
    </SlideIn>
  );
}

export function TaskSlideInContent({
  isOpen,
  taskPageProps,
}: {
  isOpen: boolean;
  taskPageProps: TaskPage.ContentProps;
}) {
  const [isDeleteModalOpen, setIsDeleteModalOpen] = React.useState(false);
  const [isMoveModalOpen, setIsMoveModalOpen] = React.useState(false);

  React.useEffect(() => {
    setIsDeleteModalOpen(false);
    setIsMoveModalOpen(false);
  }, [isOpen]);

  const state: TaskPage.ContentState = {
    ...taskPageProps,
    isDeleteModalOpen,
    openDeleteModal: () => setIsDeleteModalOpen(true),
    closeDeleteModal: () => setIsDeleteModalOpen(false),
    isMoveModalOpen,
    openMoveModal: () => setIsMoveModalOpen(true),
    closeMoveModal: () => setIsMoveModalOpen(false),
    useMinimalistDelete: true,
  };

  return <TaskContent {...state} />;
}
