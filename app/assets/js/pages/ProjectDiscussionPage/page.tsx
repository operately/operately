import React from "react";
import { useTranslation } from "react-i18next";
import { useNavigate } from "react-router";
import { type QueryClient, useQueryClient } from "@tanstack/react-query";
import { DiscussionPage, isContentEmpty, showErrorToast } from "turboui";

import type { Discussion } from "@/api";
import { useCommentSection } from "@/features/CommentSection/useCommentSection";
import { useFormattedTimePreferences } from "@/hooks/useFormattedTimePreferences";
import { useRichTextHandlers } from "@/hooks/useRichTextHandlers";
import { useReadNotificationsOnLoad } from "@/models/notifications/notificationLifecycle";
import { parsePersonForTurboUi } from "@/models/people";
import { useDiscardProjectDiscussion, usePublishProjectDiscussion } from "@/models/projects/projectDiscussionLifecycle";
import { invalidateProjectInteractionQueries } from "@/models/projects/projectInteractionQueries";
import { useOptimisticReactions } from "@/models/reactions/useOptimisticReactions";
import { useCurrentSubscriptionsQueryAdapter } from "@/models/subscriptions/useCurrentSubscriptionsQueryAdapter";
import { usePaths } from "@/routes/paths";
import { useCompanyLoaderData } from "@/routes/useCompanyLoaderData";
import { assertPresent } from "@/utils/assertions";
import { useLoadedData, useRefresh } from "./loader";

export function Page() {
  const { t } = useTranslation();
  const { discussion, isCurrentUserSubscribed } = useLoadedData();
  const { project, space } = discussion;
  assertPresent(project, "Project must be present for a project discussion");
  const paths = usePaths();
  const canEdit = discussion.permissions?.canEdit ?? false;
  const discussionsPath = paths.projectPath(project.id, { tab: "discussions" });
  const navigation: DiscussionPage.Props["navigation"] = [];
  if (space) {
    navigation.push({ to: paths.spacePath(space.id), label: space.name });
    navigation.push({ to: paths.spaceWorkMapPath(space.id, "projects"), label: t("Work Map") });
  } else {
    navigation.push({ to: paths.workMapPath("projects"), label: t("Work Map") });
  }
  navigation.push({ to: paths.projectPath(project.id, { tab: "overview" }), label: project.name });
  navigation.push({ to: discussionsPath, label: t("Discussions") });

  const context = {
    projectId: project.id,
    spaceId: space?.id ?? project.space?.id,
    resourceId: discussion.id,
    resourceType: "message" as const,
  };
  const invalidateQueries = (client: QueryClient, refetchType: "active" | "none" = "active") =>
    invalidateProjectInteractionQueries(client, context, refetchType);
  useReadNotificationsOnLoad(discussion.notifications ?? [], (client) => invalidateQueries(client, "none"));

  const pageProps: DiscussionPage.Props = {
    testId: "project-discussion-page",
    pageTitle: [discussion.title || t("Discussion"), project.name],
    navigation,
    discussion: {
      title: discussion.title,
      body: JSON.parse(discussion.body || "{}"),
      author: parsePersonForTurboUi(paths, discussion.author),
      insertedAt: new Date(discussion.publishedAt ?? discussion.insertedAt),
    },
    editLink: canEdit ? paths.projectDiscussionEditPath(discussion.id) : undefined,
    editOption: { testId: "edit", keepOutsideOnBigScreen: true },
    richTextHandlers: useRichTextHandlers({
      scope: { type: "project", id: project.id },
      taskList: { resourceType: "project_discussion", resourceId: discussion.id, field: "body", canEdit },
    }),
    formattedTimePreferences: useFormattedTimePreferences(),
  };

  if (discussion.state !== "published") {
    return (
      <UnpublishedDiscussion
        key={discussion.id}
        discussion={discussion}
        state={discussion.state}
        pageProps={pageProps}
        discussionsPath={discussionsPath}
      />
    );
  }

  return (
    <PublishedDiscussion
      discussion={discussion}
      pageProps={pageProps}
      projectId={project.id}
      isCurrentUserSubscribed={isCurrentUserSubscribed}
      invalidateQueries={invalidateQueries}
    />
  );
}

type DetailProps = { discussion: Discussion; pageProps: DiscussionPage.Props };

function UnpublishedDiscussion({
  discussion,
  state,
  discussionsPath,
  pageProps,
}: DetailProps & { state: "draft" | "scheduled"; discussionsPath: string }) {
  const { t } = useTranslation();
  const navigate = useNavigate();
  const { billingAccessState } = useCompanyLoaderData();
  const publish = usePublishProjectDiscussion();
  const discard = useDiscardProjectDiscussion();
  const onError = () => showErrorToast(t("Error"), t("Something went wrong. Please try again."));
  const canPublish = discussion.permissions?.canEdit && !isContentEmpty(discussion.body);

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
                navigate(discussionsPath);
              },
      }}
    />
  );
}

function PublishedDiscussion({
  discussion,
  pageProps,
  projectId,
  isCurrentUserSubscribed,
  invalidateQueries,
}: DetailProps & {
  projectId: string;
  isCurrentUserSubscribed: boolean;
  invalidateQueries: (client: QueryClient, refetchType?: "active" | "none") => Promise<void>;
}) {
  const client = useQueryClient();
  const refresh = useRefresh();
  const entity = { id: discussion.id, type: "message" } as const;
  const canComment = discussion.permissions?.canComment ?? false;
  const reactions = useOptimisticReactions({
    entity,
    initialReactions: discussion.reactions ?? undefined,
    onRefresh: () => invalidateQueries(client),
  });
  const comments = useCommentSection({
    entity,
    draftKeyPrefix: "project_discussion",
    mentionSearchScope: { type: "project", id: projectId },
    invalidateQueries,
    canComment,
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
        discussion.potentialSubscribers && discussion.subscriptionList
          ? {
              ...subscriptions,
              isCurrentUserSubscribed,
              canEditSubscribers: discussion.permissions?.canEdit ?? false,
            }
          : undefined
      }
    />
  );
}
