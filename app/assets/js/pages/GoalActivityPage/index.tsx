import { Trans } from "turboui";
import { useTranslation } from "react-i18next";
import * as React from "react";
import { type QueryClient } from "@tanstack/react-query";
import type { Activity, CommentThread, Goal, Reaction } from "@/api";
import * as Paper from "@/components/PaperContainer";
import * as Pages from "@/components/Pages";
import { useOptimisticReactions } from "@/models/reactions/useOptimisticReactions";

import { usePaths } from "@/routes/paths";
import { useCommentSection } from "@/features/CommentSection/useCommentSection";
import { invalidateGoalInteractionQueries } from "@/models/goals/goalLifecycle";

import { CommentSection, Avatar, CurrentSubscriptions, FormattedTime, Reactions } from "turboui";
import { useFormattedTimePreferences } from "@/hooks/useFormattedTimePreferences";
import ActivityHandler from "@/features/activities";
import { useReadNotificationsOnLoad } from "@/models/notifications/notificationLifecycle";
import { assertPresent } from "@/utils/assertions";
import { PageModule } from "@/routes/types";
import { useCurrentSubscriptionsQueryAdapter } from "@/models/subscriptions/useCurrentSubscriptionsQueryAdapter";

import { loader, useLoadedData, useRefresh } from "./loader";
import { AckCTA, AcknowledgementStatus } from "./AckCTA";

export default { name: "GoalActivityPage", loader, Page } as PageModule;

function Page() {
  const { activity, goal } = useLoadedData();

  assertPresent(activity.notifications, "Activity notifications must be defined");
  const notificationContext = activity.commentThread
    ? {
        goalId: goal.id,
        resourceId: activity.commentThread.id,
        resourceType: "comment_thread" as const,
        activityId: activity.id,
      }
    : undefined;
  useReadNotificationsOnLoad(
    activity.notifications,
    notificationContext ? (client) => invalidateGoalInteractionQueries(client, notificationContext, "none") : undefined,
  );

  return (
    <Pages.Page title={[ActivityHandler.pageHtmlTitle(activity), goal.name]}>
      <Paper.Root>
        <Nav />

        <Paper.Body>
          <ActivityHandler.PageOptions activity={activity} />
          <Title activity={activity} />
          <div className="my-8">
            <ActivityHandler.PageContent activity={activity} />
          </div>

          <AckCTA />
          <ActivityReactions activity={activity} />
          <Comments activity={activity} goal={goal} />

          <Subscriptions />
        </Paper.Body>
      </Paper.Root>
    </Pages.Page>
  );
}

function Nav() {
  const { t } = useTranslation();
  const paths = usePaths();
  const { goal } = useLoadedData();
  const items: Array<{ to: string; label: string }> = [];

  if (goal.space) {
    items.push({ to: paths.spacePath(goal.space.id), label: goal.space.name });
    items.push({ to: paths.spaceWorkMapPath(goal.space.id), label: t("Work Map") });
  }
  items.push({ to: paths.goalPath(goal.id), label: goal.name });

  return <Paper.Navigation items={items} />;
}

function Title({ activity }: { activity: Activity }) {
  const formattedTimePreferences = useFormattedTimePreferences();

  if (!activity.author) throw new Error("Activity author is unavailable");

  return (
    <div className="flex items-center gap-3">
      <Avatar person={activity.author} size={50} />
      <div>
        <div className="text-content-accent text-2xl font-bold leading-tight" data-test-id="goal-activity-title">
          <ActivityHandler.PageTitle activity={activity} />
        </div>
        <div className="inline-flex items-center gap-1">
          <Trans
            i18nKey="<author>{{name}}</author> on <date/>"
            values={{ name: activity.author.fullName }}
            components={{
              author: <span />,
              date: <FormattedTime {...formattedTimePreferences} time={activity.insertedAt} format="long-date" />,
            }}
          />
          <AcknowledgementStatus activity={activity} />
        </div>
      </div>
    </div>
  );
}

function ActivityReactions({ activity }: { activity: Activity }) {
  const thread = activity.commentThread;
  const canComment = activity.permissions?.canCommentOnThread;
  if (!thread?.reactions || typeof canComment !== "boolean") return null;

  return <ThreadReactions threadId={thread.id} reactions={thread.reactions} canComment={canComment} />;
}

function ThreadReactions({
  threadId,
  reactions,
  canComment,
}: {
  threadId: string;
  reactions: Reaction[];
  canComment: boolean;
}) {
  const refresh = useRefresh();
  const form = useOptimisticReactions({
    entity: { id: threadId, type: "comment_thread" },
    initialReactions: reactions,
    onRefresh: refresh,
  });

  return <Reactions {...form} size={24} canAddReaction={canComment} />;
}

function Comments({ activity, goal }: { activity: Activity; goal: Goal }) {
  const thread = activity.commentThread;
  const canComment = activity.permissions?.canCommentOnThread;
  if (!thread || typeof canComment !== "boolean") return null;

  return <ThreadComments activity={activity} goal={goal} thread={thread} canComment={canComment} />;
}

function ThreadComments({
  activity,
  goal,
  thread,
  canComment,
}: {
  activity: Activity;
  goal: Goal;
  thread: CommentThread;
  canComment: boolean;
}) {
  const { t } = useTranslation();
  const context = {
    goalId: goal.id,
    resourceId: thread.id,
    resourceType: "comment_thread" as const,
    activityId: activity.id,
  };

  function invalidateQueries(client: QueryClient, refetchType: "active" | "none") {
    return invalidateGoalInteractionQueries(client, context, refetchType);
  }

  const props = useCommentSection({
    entity: { id: thread.id, type: "comment_thread" },
    draftKeyPrefix: "goal_discussion",
    mentionSearchScope: { type: "goal", id: goal.id },
    invalidateQueries,
    canComment,
    acknowledgedAt: thread.acknowledgedAt,
    acknowledgedBy: thread.acknowledgedBy,
    ackLabel: activity.action === "goal_closing" ? t("Retrospective") : undefined,
  });

  if (!props) return null;

  return (
    <>
      <div className="border-t border-stroke-base mt-8" />
      <CommentSection {...props} />
    </>
  );
}

function Subscriptions() {
  const refresh = useRefresh();
  const { activity, goal, isCurrentUserSubscribed } = useLoadedData();

  const subscriptionsState = useCurrentSubscriptionsQueryAdapter({
    potentialSubscribers: activity.commentThread?.potentialSubscribers ?? [],
    subscriptionList: activity.commentThread?.subscriptionList,
    resourceName: "discussion",
    type: "comment_thread",
    onRefresh: refresh,
  });

  if (!activity.commentThread?.potentialSubscribers || !activity.commentThread?.subscriptionList) return null;

  return (
    <div className="border-t border-stroke-base mt-16 pt-8">
      <CurrentSubscriptions
        {...subscriptionsState}
        isCurrentUserSubscribed={isCurrentUserSubscribed}
        canEditSubscribers={goal.permissions?.canEdit || false}
      />
    </div>
  );
}
