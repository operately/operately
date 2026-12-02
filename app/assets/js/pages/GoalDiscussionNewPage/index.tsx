import * as Goals from "@/models/goals";
import * as React from "react";
import { useTranslation } from "react-i18next";
import { useRichEditorHandlers } from "@/hooks/useRichEditorHandlers";
import { useFormattedTimePreferences } from "@/hooks/useFormattedTimePreferences";
import { useScheduleFlow } from "@/hooks/useScheduleFlow";
import { NewDiscussionPage } from "turboui";
import { usePaths } from "@/routes/paths";
import { loader, useLoadedData } from "./loader";
import { Navigate, useNavigate } from "react-router";
import { useSubscriptionsAdapter } from "@/models/subscriptions";

import { useGoalDiscussionNavigation } from "@/features/goals/useGoalDiscussionNavigation";
import type { PageModule } from "@/routes/types";

export default { name: "GoalDiscussionNewPage", loader, Page } as PageModule;

function Page() {
  const { t } = useTranslation();
  const { goal } = useLoadedData();
  const paths = usePaths();
  const navigate = useNavigate();
  const create = Goals.useCreateGoalDiscussion();
  const subscribers = useSubscriptionsAdapter(goal.potentialSubscribers ?? [], {
    ignoreMe: true,
    notifyPrioritySubscribers: true,
    ...(goal.space ? { spaceName: goal.space.name } : { goalName: goal.name }),
  });
  const scheduleFlow = useScheduleFlow();
  const richTextHandlers = useRichEditorHandlers({ scope: { type: "goal", id: goal.id } });
  const formattedTimePreferences = useFormattedTimePreferences();

  const discussionsPath = paths.goalPath(goal.id, { tab: "discussions" });
  const navigation = useGoalDiscussionNavigation(goal);
  if (!goal.permissions?.canEdit || goal.isClosed) return <Navigate replace to={discussionsPath} />;

  return (
    <NewDiscussionPage
      pageTitle={[t("New Discussion"), goal.name]}
      navigation={navigation}
      subscribers={subscribers}
      cancelPath={discussionsPath}
      richTextHandlers={richTextHandlers}
      formattedTimePreferences={formattedTimePreferences}
      scheduleFlow={scheduleFlow}
      onSubmit={async ({ title, message, state, scheduledAt }) => {
        const { discussion } = await create.mutateAsync({
          goalId: goal.id,
          title,
          message: JSON.stringify(message),
          scheduledAt,
          postAsDraft: state === "draft",
          sendNotificationsToEveryone: subscribers.notifyEveryone,
          subscriberIds: subscribers.currentSubscribersList,
        });
        navigate(paths.goalDiscussionPath(discussion.id));
      }}
    />
  );
}
