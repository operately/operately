import React from "react";
import { useTranslation } from "react-i18next";
import { useNavigate } from "react-router";
import { DiscussionEditPage } from "turboui";

import { useMe } from "@/contexts/CurrentCompanyContext";
import { useFormattedTimePreferences } from "@/hooks/useFormattedTimePreferences";
import { useRichEditorHandlers } from "@/hooks/useRichEditorHandlers";
import { useScheduleFlow } from "@/hooks/useScheduleFlow";
import { useDeleteDiscussion, useEditDiscussion } from "@/models/discussions";
import { useDiscussionEditNotifications } from "@/models/discussions/useDiscussionEditNotifications";
import { compareIds, usePaths } from "@/routes/paths";
import type { PageModule } from "@/routes/types";
import { useCompanyLoaderData } from "@/routes/useCompanyLoaderData";

import { loader, useLoadedData } from "./loader";

export default { name: "DiscussionEditPage", loader, Page } as PageModule;

function Page() {
  const { discussion } = useLoadedData();
  return <EditPage key={discussion.id} discussion={discussion} />;
}

function EditPage({ discussion }: ReturnType<typeof useLoadedData>) {
  const { t } = useTranslation();
  const { space } = discussion;
  const me = useMe();
  const paths = usePaths();
  const navigate = useNavigate();
  const { billingAccessState } = useCompanyLoaderData();
  const update = useEditDiscussion(space.id);
  const discard = useDeleteDiscussion(space.id);
  const scheduleFlow = useScheduleFlow({ initialScheduledAt: discussion.scheduledAt });
  const richTextHandlers = useRichEditorHandlers({ scope: { type: "space", id: space.id } });
  const formattedTimePreferences = useFormattedTimePreferences();
  const { subscriptions, editNotificationRecipientIds } = useDiscussionEditNotifications(discussion);
  const isAuthor = Boolean(discussion.author && me && compareIds(me.id, discussion.author.id));
  const canDiscard =
    billingAccessState?.accessState !== "read_only" && (isAuthor || discussion.permissions?.hasFullAccess);

  return (
    <DiscussionEditPage
      pageTitle={[t("Edit"), discussion.title, space.name]}
      navigation={[
        { to: paths.spacePath(space.id), label: space.name },
        { to: paths.spaceDiscussionsPath(space.id), label: t("Discussions") },
      ]}
      discussion={discussion}
      cancelPath={paths.discussionPath(discussion.id)}
      richTextHandlers={richTextHandlers}
      formattedTimePreferences={formattedTimePreferences}
      scheduleFlow={scheduleFlow}
      subscriptions={subscriptions}
      canPublish={isAuthor}
      discardDraft={
        canDiscard
          ? {
              onDiscard: async () => {
                await discard.mutateAsync({ id: discussion.id });
              },
              onSuccess: () => navigate(paths.spaceDiscussionsPath(space.id)),
            }
          : undefined
      }
      onSubmit={async ({ title, message, state, scheduledAt }) => {
        const result = await update.mutateAsync({
          id: discussion.id,
          title,
          body: JSON.stringify(message),
          state,
          scheduledAt,
          editNotificationRecipientIds,
        });
        navigate(paths.discussionPath(result.discussion.id));
      }}
    />
  );
}
