import React from "react";
import { useTranslation } from "react-i18next";
import { useQueryClient } from "@tanstack/react-query";
import { showErrorToast, type WorkMapV2PageProps } from "turboui";
import Api, { type PeopleSearchInput, type WorkMapsGetSettingsResult } from "@/api";
import { serializeContextualDate } from "@/models/contextualDates";
import { useUpdateGoalChampion, useUpdateGoalDueDate, useUpdateGoalReviewer } from "@/models/goals";
import { useUpdateProjectChampion, useUpdateProjectDueDate, useUpdateProjectReviewer } from "@/models/projects";
import { useQuerySearch } from "@/models/search/useQuerySearch";
import { invalidateWorkMapSettingsQueries } from "@/models/workMap";
import { idWithoutComments } from "@/routes/paths";

export function useItemEditing({
  dueDateEditableItemIds,
  reviewerEditableItemIds,
}: WorkMapsGetSettingsResult): NonNullable<WorkMapV2PageProps["itemEditing"]> {
  const { t } = useTranslation();
  const client = useQueryClient();
  const goalDueDate = useUpdateGoalDueDate();
  const projectDueDate = useUpdateProjectDueDate();
  const goalChampion = useUpdateGoalChampion();
  const projectChampion = useUpdateProjectChampion();
  const goalReviewer = useUpdateGoalReviewer();
  const projectReviewer = useUpdateProjectReviewer();
  const editableDueDates = React.useMemo(
    () => new Set(dueDateEditableItemIds.map(idWithoutComments)),
    [dueDateEditableItemIds],
  );
  const editablePeople = React.useMemo(
    () => new Set(reviewerEditableItemIds.map(idWithoutComments)),
    [reviewerEditableItemIds],
  );
  const search = useQuerySearch((input: PeopleSearchInput) => Api.people.searchQueryOptions(input), {});

  return {
    canEditDueDate: (id) => editableDueDates.has(idWithoutComments(id)),
    canEditPeople: (id) => editablePeople.has(idWithoutComments(id)),
    searchPeople: React.useCallback(
      async (item, query) => {
        try {
          const result = await search({
            query: query.trim(),
            searchScopeType: item.space ? "space" : "company",
            searchScopeId: item.space?.id,
            ignoredIds: [item.owner?.id, item.reviewer?.id].filter((id): id is string => Boolean(id)),
          });
          return result.people;
        } catch {
          showErrorToast(t("Couldn't load people"), t("Please try again."));
          return [];
        }
      },
      [search, t],
    ),
    saveDueDate: async (item, date) => {
      const dueDate = serializeContextualDate(date);
      try {
        const result =
          item.type === "goal"
            ? await goalDueDate.mutateAsync({ goalId: item.id, dueDate })
            : await projectDueDate.mutateAsync({ projectId: item.id, dueDate });
        if (!result.success) throw new Error("Work Map due date update failed");
      } catch {
        showErrorToast(t("Failed to update due date."), t("Please try again."));
      }
    },
    savePerson: async (item, role, person) => {
      const personId = person?.id ?? null;
      try {
        let result;
        if (role === "champion") {
          result =
            item.type === "goal"
              ? await goalChampion.mutateAsync({ goalId: item.id, championId: personId })
              : await projectChampion.mutateAsync({ projectId: item.id, championId: personId });
        } else {
          result =
            item.type === "goal"
              ? await goalReviewer.mutateAsync({ goalId: item.id, reviewerId: personId })
              : await projectReviewer.mutateAsync({ projectId: item.id, reviewerId: personId });
        }
        if (!result.success) throw new Error("Work Map role update failed");
        await invalidateWorkMapSettingsQueries(client);
      } catch {
        const title = role === "reviewer" ? t("Couldn’t update the reviewer") : t("Error");
        showErrorToast(title, t("Please try again."));
      }
    },
  };
}
