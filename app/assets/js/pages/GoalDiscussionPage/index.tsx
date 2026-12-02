import React from "react";
import { useCommentSection } from "@/features/CommentSection/useCommentSection";
import { invalidateGoalInteractionQueries } from "@/models/goals/goalLifecycle";
import { useTranslation } from "react-i18next";
import { DiscussionPage, isContentEmpty, showErrorToast } from "turboui";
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
import { useNavigate } from "react-router";
import { useGoalDiscussionNavigation } from "@/features/goals/useGoalDiscussionNavigation";
import { useDiscardGoalDiscussion, usePublishGoalDiscussion } from "@/models/goals/goalDiscussionLifecycle";
import { useCompanyLoaderData } from "@/routes/useCompanyLoaderData";
import { loader, useLoadedData } from "./loader";

export default { name: "GoalDiscussionPage", loader, Page } as PageModule;

function Page() {
  const { discussion, goal } = useLoadedData();
  const paths = usePaths();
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
  useReadNotificationsOnLoad(discussion.notifications ?? [], (client) => invalidateQueries(client, "none"));

  const pageProps: DiscussionPage.Props = {
    testId: "goal-discussion-page",
    pageTitle: [discussion.title, goal.name],
    navigation: useGoalDiscussionNavigation(goal, "projects"),
    discussion: {
      title: discussion.title,
      body: JSON.parse(discussion.body ?? "{}"),
      author: parsePersonForTurboUi(paths, discussion.author),
      insertedAt: new Date(discussion.publishedAt ?? discussion.insertedAt),
    },
    editLink: canEdit ? paths.goalDiscussionEditPath(discussion.id) : undefined,
    editOption: { testId: "edit", keepOutsideOnBigScreen: true },
    richTextHandlers,
    formattedTimePreferences: useFormattedTimePreferences(),
  };

  if (discussion.state !== "published") {
    return (
      <UnpublishedDiscussion
        key={discussion.id}
        pageProps={pageProps}
        state={discussion.state}
        discussion={discussion}
        goal={goal}
      />
    );
  }
  return (
    <PublishedDiscussion
      pageProps={pageProps}
      discussion={discussion}
      goal={goal}
      invalidateQueries={invalidateQueries}
    />
  );
}

type DetailProps = ReturnType<typeof useLoadedData> & { pageProps: DiscussionPage.Props };

function UnpublishedDiscussion({ pageProps, discussion, goal, state }: DetailProps & { state: "draft" | "scheduled" }) {
  const { t } = useTranslation();
  const paths = usePaths();
  const navigate = useNavigate();
  const { billingAccessState } = useCompanyLoaderData();
  const publish = usePublishGoalDiscussion(goal.id);
  const discard = useDiscardGoalDiscussion(goal.id);
  const onError = () => showErrorToast(t("Error"), t("Something went wrong. Please try again."));
  const canPublish = goal.permissions?.canEdit && !isContentEmpty(discussion.body);

  return (
    <DiscussionPage
      {...pageProps}
      draft={{
        state,
        updatedAt: discussion.updatedAt,
        scheduledAt: discussion.scheduledAt,
        publishing: publish.isPending,
        onPublish: canPublish ? () => publish.mutate({ id: discussion.id }, { onError }) : undefined,
        onDiscard:
          billingAccessState?.accessState === "read_only"
            ? undefined
            : async () => {
                await discard.mutateAsync({ id: discussion.id }, { onError });
                navigate(paths.goalPath(goal.id, { tab: "discussions" }));
              },
      }}
    />
  );
}

function PublishedDiscussion({
  pageProps,
  discussion,
  goal,
  invalidateQueries,
}: DetailProps & { invalidateQueries: (client: QueryClient, refetchType?: "active" | "none") => Promise<void> }) {
  const me = useMe();
  const client = useQueryClient();
  const canComment = goal.permissions?.canComment ?? false;
  const canEdit = goal.permissions?.canEdit ?? false;
  const entity = { id: discussion.id, type: "message" } as const;
  const refresh = () => invalidateQueries(client);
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
      {...pageProps}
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
    />
  );
}
