import * as Projects from "@/models/projects";
import * as React from "react";
import { useTranslation } from "react-i18next";
import { useRichEditorHandlers } from "@/hooks/useRichEditorHandlers";
import { useFormattedTimePreferences } from "@/hooks/useFormattedTimePreferences";
import { useScheduleFlow } from "@/hooks/useScheduleFlow";
import { DiscussionEditPage } from "turboui";
import { usePaths } from "@/routes/paths";
import { useLoadedData } from "./loader";
import { Navigate, useNavigate } from "react-router";
import { assertPresent } from "@/utils/assertions";
import { useDiscussionEditNotifications } from "@/models/discussions/useDiscussionEditNotifications";

export function Page() {
  const { discussion } = useLoadedData();
  const paths = usePaths();
  if (!discussion.permissions?.canEdit) return <Navigate replace to={paths.projectDiscussionPath(discussion.id)} />;
  assertPresent(discussion.project, "project must be present in discussion");
  return <EditPage key={discussion.id} discussion={discussion} project={discussion.project} />;
}

function EditPage({ discussion, project }: { discussion: Projects.Discussion; project: Projects.Project }) {
  const { t } = useTranslation();
  const paths = usePaths();
  const navigate = useNavigate();
  const update = Projects.useUpdateProjectDiscussion();
  const scheduleFlow = useScheduleFlow({ initialScheduledAt: discussion.scheduledAt });
  const richTextHandlers = useRichEditorHandlers({ scope: { type: "project", id: project.id } });
  const formattedTimePreferences = useFormattedTimePreferences();
  const { subscriptions, editNotificationRecipientIds } = useDiscussionEditNotifications(discussion);

  const navigation: DiscussionEditPage.Props["navigation"] = [];
  if (discussion.space) navigation.push({ to: paths.spacePath(discussion.space.id), label: discussion.space.name });
  navigation.push({ to: paths.projectPath(project.id), label: project.name });

  return (
    <DiscussionEditPage
      pageTitle={[t("Edit"), discussion.title, project.name]}
      navigation={navigation}
      discussion={discussion}
      cancelPath={paths.projectDiscussionPath(discussion.id)}
      richTextHandlers={richTextHandlers}
      formattedTimePreferences={formattedTimePreferences}
      scheduleFlow={scheduleFlow}
      subscriptions={subscriptions}
      onSubmit={async ({ title, message, state, scheduledAt }) => {
        const result = await update.mutateAsync({
          id: discussion.id,
          title,
          message: JSON.stringify(message),
          state,
          scheduledAt,
          editNotificationRecipientIds,
        });
        navigate(paths.projectDiscussionPath(result.discussion.id));
      }}
    />
  );
}
