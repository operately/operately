import React from "react";
import { useCommentSection } from "@/features/CommentSection/useCommentSection";
import { invalidateGoalInteractionQueries } from "@/models/goals/goalLifecycle";
import { useTranslation } from "react-i18next";
import { DiscussionPage } from "turboui";
import { useFormattedTimePreferences } from "@/hooks/useFormattedTimePreferences";
import { useRichTextHandlers } from "@/hooks/useRichTextHandlers";
import { parsePersonForTurboUi } from "@/models/people";
import { type QueryClient, useQueryClient } from "@tanstack/react-query";
import { useMe } from "@/contexts/CurrentCompanyContext";
import { useReadNotificationsOnLoad } from "@/models/notifications/notificationLifecycle";
import { useOptimisticReactions } from "@/models/reactions/useOptimisticReactions";
import { useCurrentSubscriptionsQueryAdapter } from "@/models/subscriptions/useCurrentSubscriptionsQueryAdapter";
import { compareIds, usePaths } from "@/routes/paths";
import type { PageModule } from "@/routes/types";
import { loader, useLoadedData } from "./loader";

export default { name: "GoalDiscussionPage", loader, Page } as PageModule;

function Page() {
  const { discussion, goal } = useLoadedData();
  const { t } = useTranslation();
  const paths = usePaths();
  const me = useMe();
  const client = useQueryClient();
  const canComment = goal.permissions?.canComment ?? false;
  const canEdit = goal.permissions?.canEdit ?? false;
  const richTextHandlers = useRichTextHandlers({
    scope: { type: "goal", id: goal.id },
    taskList: { resourceType: "goal_discussion", resourceId: discussion.id, field: "body", canEdit },
  });

  const entity = { id: discussion.id, type: "message" } as const;

  function invalidateQueries(client: QueryClient, refetchType: "active" | "none" = "active") {
    return invalidateGoalInteractionQueries(
      client,
      { goalId: goal.id, resourceId: entity.id, resourceType: entity.type },
      refetchType,
    );
  }

  const refresh = () => invalidateQueries(client);
  useReadNotificationsOnLoad(discussion.notifications ?? [], (client) => invalidateQueries(client, "none"));

  const reactions = useOptimisticReactions({
    entity,
    initialReactions: discussion.reactions ?? undefined,
    onRefresh: refresh,
  });
  const comments = useCommentSection({
    entity,
    draftKeyPrefix: "goal_discussion",
    mentionSearchScope: { type: "goal", id: goal.id },
    canComment,
    invalidateQueries,
  });
  const subscriptions = useCurrentSubscriptionsQueryAdapter({
    type: entity.type,
    resourceName: "discussion",
    subscriptionList: discussion.subscriptionList,
    potentialSubscribers: discussion.potentialSubscribers ?? [],
    onRefresh: refresh,
  });

  return (
    <DiscussionPage
      testId="goal-discussion-page"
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
      reactions={{ ...reactions, size: 24, canAddReaction: canComment }}
      comments={comments ?? undefined}
      subscriptions={
        discussion.subscriptionList
          ? {
              ...subscriptions,
              isCurrentUserSubscribed: subscriptions.subscribedPeople.some((subscriber) =>
                compareIds(subscriber.person?.id, me?.id),
              ),
              canEditSubscribers: canEdit,
            }
          : undefined
      }
      richTextHandlers={richTextHandlers}
      formattedTimePreferences={useFormattedTimePreferences()}
    />
  );
}
