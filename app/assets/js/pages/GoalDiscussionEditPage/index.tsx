import * as Goals from "@/models/goals";
import * as React from "react";
import { useTranslation } from "react-i18next";
import { useRichEditorHandlers } from "@/hooks/useRichEditorHandlers";
import { useFormattedTimePreferences } from "@/hooks/useFormattedTimePreferences";
import { useScheduleFlow } from "@/hooks/useScheduleFlow";
import { DiscussionEditPage } from "turboui";
import { usePaths } from "@/routes/paths";
import { loader, useLoadedData } from "../GoalDiscussionPage/loader";
import { Navigate, useNavigate } from "react-router";
import { useGoalDiscussionNavigation } from "@/features/goals/useGoalDiscussionNavigation";
import type { PageModule } from "@/routes/types";
import { useDiscussionEditNotifications } from "@/models/discussions/useDiscussionEditNotifications";
import { useDiscardGoalDiscussion } from "@/models/goals/goalDiscussionLifecycle";
import { useCompanyLoaderData } from "@/routes/useCompanyLoaderData";

export default { name: "GoalDiscussionEditPage", loader, Page } as PageModule;

function Page() {
  const { discussion, goal } = useLoadedData();
  const paths = usePaths();
  if (!goal.permissions?.canEdit) return <Navigate replace to={paths.goalDiscussionPath(discussion.id)} />;
  return <EditPage key={discussion.id} discussion={discussion} goal={goal} />;
}

function EditPage({ discussion, goal }: ReturnType<typeof useLoadedData>) {
  const { t } = useTranslation();
  const paths = usePaths();
  const navigate = useNavigate();
  const { billingAccessState } = useCompanyLoaderData();
  const update = Goals.useEditGoalDiscussion(goal.id);
  const discard = useDiscardGoalDiscussion(goal.id);
  const scheduleFlow = useScheduleFlow({ initialScheduledAt: discussion.scheduledAt });
  const richTextHandlers = useRichEditorHandlers({ scope: { type: "goal", id: goal.id } });
  const formattedTimePreferences = useFormattedTimePreferences();
  const { subscriptions, editNotificationRecipientIds } = useDiscussionEditNotifications(discussion);

  const navigation = useGoalDiscussionNavigation(goal);

  return (
    <DiscussionEditPage
      pageTitle={[t("Edit"), discussion.title, goal.name]}
      navigation={navigation}
      discussion={discussion}
      cancelPath={paths.goalDiscussionPath(discussion.id)}
      richTextHandlers={richTextHandlers}
      formattedTimePreferences={formattedTimePreferences}
      scheduleFlow={scheduleFlow}
      subscriptions={subscriptions}
      discardDraft={
        billingAccessState?.accessState === "read_only"
          ? undefined
          : {
              onDiscard: async () => {
                await discard.mutateAsync({ id: discussion.id });
              },
              onSuccess: () => navigate(paths.goalPath(goal.id, { tab: "discussions" })),
            }
      }
      onSubmit={async ({ title, message, state, scheduledAt }) => {
        await update.mutateAsync({
          discussionId: discussion.id,
          title,
          message: JSON.stringify(message),
          state,
          scheduledAt,
          editNotificationRecipientIds,
        });
        navigate(paths.goalDiscussionPath(discussion.id));
      }}
    />
  );
}
