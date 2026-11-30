import React from "react";
import { useTranslation } from "react-i18next";

export function TaskListEmptyState({ showCreationPrompt }: { showCreationPrompt: boolean }) {
  const { t } = useTranslation();

  return (
    <div className="bg-surface-base px-4 py-3 text-left text-sm text-content-subtle sm:text-center">
      {showCreationPrompt ? (
        <>
          <span className="sm:hidden">{t("Tap + to add a task.")}</span>
          <span className="hidden sm:inline">{t("Click + or press c to add a task, or drag a task here.")}</span>
        </>
      ) : (
        t("No tasks yet.")
      )}
    </div>
  );
}
