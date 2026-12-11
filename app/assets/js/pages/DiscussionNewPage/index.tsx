import React from "react";
import { useTranslation } from "react-i18next";
import { Navigate, useNavigate } from "react-router";
import { NewDiscussionPage } from "turboui";

import { useFormattedTimePreferences } from "@/hooks/useFormattedTimePreferences";
import { useRichEditorHandlers } from "@/hooks/useRichEditorHandlers";
import { useScheduleFlow } from "@/hooks/useScheduleFlow";
import { usePostDiscussion } from "@/models/discussions";
import { useSubscriptionsAdapter } from "@/models/subscriptions";
import { usePaths } from "@/routes/paths";
import type { PageModule } from "@/routes/types";

import { loader, useLoadedData } from "./loader";

export default { name: "DiscussionNewPage", loader, Page } as PageModule;

function Page() {
  const { t } = useTranslation();
  const { space } = useLoadedData();
  const paths = usePaths();
  const navigate = useNavigate();
  const create = usePostDiscussion();
  const subscribers = useSubscriptionsAdapter(space.potentialSubscribers ?? [], {
    ignoreMe: true,
    spaceName: space.name,
  });
  const scheduleFlow = useScheduleFlow();
  const richTextHandlers = useRichEditorHandlers({ scope: { type: "space", id: space.id } });
  const formattedTimePreferences = useFormattedTimePreferences();
  const discussionsPath = paths.spaceDiscussionsPath(space.id);

  if (!space.permissions?.canEdit) return <Navigate replace to={discussionsPath} />;

  return (
    <NewDiscussionPage
      pageTitle={[t("New Discussion"), space.name]}
      navigation={[
        { to: paths.spacePath(space.id), label: space.name },
        { to: discussionsPath, label: t("Discussions") },
      ]}
      subscribers={subscribers}
      cancelPath={discussionsPath}
      richTextHandlers={richTextHandlers}
      formattedTimePreferences={formattedTimePreferences}
      scheduleFlow={scheduleFlow}
      onSubmit={async ({ title, message, state, scheduledAt }) => {
        const { discussion } = await create.mutateAsync({
          spaceId: space.id,
          title,
          body: JSON.stringify(message),
          scheduledAt,
          postAsDraft: state === "draft",
          sendNotificationsToEveryone: subscribers.notifyEveryone,
          subscriberIds: subscribers.currentSubscribersList,
        });
        navigate(paths.discussionPath(discussion.id));
      }}
    />
  );
}
