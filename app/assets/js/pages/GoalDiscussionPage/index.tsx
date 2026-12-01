import React from "react";
import { useCommentSection } from "@/features/CommentSection/useCommentSection";
import { invalidateGoalInteractionQueries } from "@/models/goals/goalLifecycle";
import { useTranslation } from "react-i18next";
import { TemplateDiscussionPage } from "turboui";
import { useFormattedTimePreferences } from "@/hooks/useFormattedTimePreferences";
import { useRichTextHandlers } from "@/hooks/useRichTextHandlers";
import { parsePersonForTurboUi } from "@/models/people";
import { usePaths } from "@/routes/paths";
import type { PageModule } from "@/routes/types";
import { loader, useLoadedData } from "./loader";

export default { name: "GoalDiscussionPage", loader, Page } as PageModule;

function Page() {
  const { discussion, goal } = useLoadedData();
  const { t } = useTranslation();
  const paths = usePaths();
  const canEdit = goal.permissions?.canEdit ?? false;
  const richTextHandlers = useRichTextHandlers({
    scope: { type: "goal", id: goal.id },
    taskList: { resourceType: "goal_discussion", resourceId: discussion.id, field: "body", canEdit },
  });

  const comments = useCommentSection({
    entity: { id: discussion.id, type: "message" },
    draftKeyPrefix: "goal_discussion",
    mentionSearchScope: { type: "goal", id: goal.id },
    canComment: goal.permissions?.canComment ?? false,
    invalidateQueries: (client, refetchType) =>
      invalidateGoalInteractionQueries(
        client,
        { goalId: goal.id, resourceId: discussion.id, resourceType: "message" },
        refetchType,
      ),
  });

  return (
    <TemplateDiscussionPage
      pageTitle={[discussion.title, goal.name]}
      navigation={[
        ...(goal.space
          ? [
              { to: paths.spacePath(goal.space.id), label: goal.space.name },
              { to: paths.spaceWorkMapPath(goal.space.id, "projects"), label: t("Work Map") },
            ]
          : [{ to: paths.workMapPath("goals"), label: t("Work Map") }]),
        { to: paths.goalPath(goal.id), label: goal.name },
        { to: paths.goalPath(goal.id, { tab: "discussions" }), label: t("Discussions") },
      ]}
      discussion={{
        title: discussion.title,
        body: JSON.parse(discussion.body ?? "{}"),
        author: parsePersonForTurboUi(paths, discussion.author),
        insertedAt: new Date(discussion.publishedAt ?? discussion.insertedAt),
      }}
      editLink={canEdit ? paths.goalDiscussionEditPath(discussion.id) : undefined}
      editOption={{ testId: "edit", keepOutsideOnBigScreen: true }}
      comments={comments ?? undefined}
      richTextHandlers={richTextHandlers}
      formattedTimePreferences={useFormattedTimePreferences()}
    />
  );
}
