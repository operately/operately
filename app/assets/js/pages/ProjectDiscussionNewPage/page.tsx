import * as Projects from "@/models/projects";
import * as React from "react";
import { useTranslation } from "react-i18next";
import { useRichEditorHandlers } from "@/hooks/useRichEditorHandlers";
import { useFormattedTimePreferences } from "@/hooks/useFormattedTimePreferences";
import { useScheduleFlow } from "@/hooks/useScheduleFlow";
import { NewDiscussionPage } from "turboui";
import { usePaths } from "@/routes/paths";
import { useLoadedData } from "./loader";
import { Navigate, useNavigate } from "react-router";
import { useSubscriptionsAdapter } from "@/models/subscriptions";

export function Page() {
  const { t } = useTranslation();
  const { project } = useLoadedData();
  const paths = usePaths();
  const navigate = useNavigate();
  const create = Projects.useCreateProjectDiscussion();
  const subscribers = useSubscriptionsAdapter(project.potentialSubscribers ?? [], {
    ignoreMe: true,
    projectName: project.name,
  });
  const scheduleFlow = useScheduleFlow();
  const richTextHandlers = useRichEditorHandlers({ scope: { type: "project", id: project.id } });
  const formattedTimePreferences = useFormattedTimePreferences();

  const discussionsPath = paths.projectPath(project.id, { tab: "discussions" });
  if (!project.permissions?.canEdit) return <Navigate replace to={discussionsPath} />;
  const navigation: NewDiscussionPage.Props["navigation"] = [];
  if (project.space) {
    navigation.push({ to: paths.spacePath(project.space.id), label: project.space.name });
    navigation.push({ to: paths.spaceWorkMapPath(project.space.id, "projects"), label: t("Work Map") });
  } else {
    navigation.push({ to: paths.workMapPath("projects"), label: t("Work Map") });
  }
  navigation.push({ to: paths.projectPath(project.id, { tab: "overview" }), label: project.name });
  navigation.push({ to: discussionsPath, label: t("Discussions") });

  return (
    <NewDiscussionPage
      pageTitle={[t("New Discussion"), project.name]}
      navigation={navigation}
      subscribers={subscribers}
      cancelPath={discussionsPath}
      richTextHandlers={richTextHandlers}
      formattedTimePreferences={formattedTimePreferences}
      scheduleFlow={scheduleFlow}
      onSubmit={async ({ title, message, state, scheduledAt }) => {
        const { discussion } = await create.mutateAsync({
          projectId: project.id,
          title,
          message: JSON.stringify(message),
          scheduledAt,
          postAsDraft: state === "draft",
          sendNotificationsToEveryone: subscribers.notifyEveryone,
          subscriberIds: subscribers.currentSubscribersList,
        });
        navigate(paths.projectDiscussionPath(discussion.id));
      }}
    />
  );
}
