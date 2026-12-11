import type { QueryClient } from "@tanstack/react-query";
import React from "react";
import { useTranslation } from "react-i18next";
import { useNavigate } from "react-router";
import { IconEdit, IconTrash, SpaceDiscussionPage } from "turboui";

import { useMe } from "@/contexts/CurrentCompanyContext";
import { useCommentSection } from "@/features/CommentSection/useCommentSection";
import { useFormattedTimePreferences } from "@/hooks/useFormattedTimePreferences";
import { useRichEditorHandlers } from "@/hooks/useRichEditorHandlers";
import { useDeleteDiscussion, usePublishDiscussion } from "@/models/discussions";
import {
  invalidateDiscussionInteractionQueries,
  invalidateDiscussionQueries,
} from "@/models/discussions/discussionQueries";
import { useReadNotificationsOnLoad } from "@/models/notifications/notificationLifecycle";
import { useOptimisticReactions } from "@/models/reactions/useOptimisticReactions";
import { useTaskList } from "@/models/richContent/taskListLifecycle";
import { useCurrentSubscriptionsQueryAdapter } from "@/models/subscriptions/useCurrentSubscriptionsQueryAdapter";
import { compareIds, usePaths } from "@/routes/paths";

import { useLoadedData, useRefresh } from "./loader";

export function Page() {
  const { t } = useTranslation();
  const { discussion, isCurrentUserSubscribed } = useLoadedData();
  const { id, space, permissions } = discussion;
  const paths = usePaths();
  const navigate = useNavigate();
  const me = useMe();
  const { mutateAsync: deleteDiscussion } = useDeleteDiscussion(space.id);
  const { mutateAsync: publishDiscussion } = usePublishDiscussion(space.id);
  const { mentionedPersonLookup } = useRichEditorHandlers();
  const formattedTimePreferences = useFormattedTimePreferences();
  const taskList = useTaskList({
    resourceType: "space_discussion",
    resourceId: id,
    field: "body",
    canEdit: permissions.canEdit,
  });

  useReadNotificationsOnLoad(discussion.notifications ?? [], (client) =>
    invalidateDiscussionQueries(client, { spaceId: space.id, discussionId: id }, "none"),
  );

  const discussionsPath = paths.spaceDiscussionsPath(space.id);
  const editPath = paths.discussionEditPath(id);
  const isAuthor = Boolean(discussion.author && me && compareIds(me.id, discussion.author.id));
  const options: NonNullable<SpaceDiscussionPage.Props["options"]> = [];

  if (isAuthor) {
    options.push({
      type: "link",
      icon: IconEdit,
      label: t("Edit"),
      link: editPath,
      testId: "edit-discussion",
      keepOutsideOnBigScreen: true,
    });

    if (discussion.state === "published") {
      options.push({
        type: "action",
        icon: IconTrash,
        label: t("Delete"),
        testId: "delete-discussion",
        onClick: async () => {
          await deleteDiscussion({ id });
          navigate(discussionsPath);
        },
      });
    }
  }

  const pageProps: SpaceDiscussionPage.Props = {
    discussion,
    navigation: [
      { to: paths.spacePath(space.id), label: space.name },
      { to: discussionsPath, label: t("Discussions") },
    ],
    options,
    taskList,
    mentionedPersonLookup,
    formattedTimePreferences,
  };

  if (discussion.state === "published") {
    return (
      <PublishedDiscussion
        key={id}
        discussion={discussion}
        pageProps={pageProps}
        isCurrentUserSubscribed={isCurrentUserSubscribed}
      />
    );
  }

  return (
    <SpaceDiscussionPage
      key={id}
      {...pageProps}
      draftActions={{ editPath, onPublish: isAuthor ? () => publishDiscussion({ id }) : undefined }}
      discardDraft={
        isAuthor || permissions.hasFullAccess
          ? {
              onDiscard: async () => {
                await deleteDiscussion({ id });
              },
              onSuccess: () => navigate(discussionsPath),
            }
          : undefined
      }
    />
  );
}

function PublishedDiscussion({
  discussion,
  pageProps,
  isCurrentUserSubscribed,
}: ReturnType<typeof useLoadedData> & { pageProps: SpaceDiscussionPage.Props }) {
  const refresh = useRefresh();
  const context = { spaceId: discussion.space.id, discussionId: discussion.id };
  const entity = { id: discussion.id, type: "message" } as const;
  const reactions = useOptimisticReactions({
    entity,
    initialReactions: discussion.reactions ?? undefined,
    onRefresh: refresh,
  });
  const comments = useCommentSection({
    entity,
    mentionSearchScope: { type: "space", id: context.spaceId },
    invalidateQueries: (client: QueryClient, refetchType) =>
      invalidateDiscussionInteractionQueries(client, context, refetchType),
    canComment: discussion.permissions.canComment,
  });
  const subscriptions = useCurrentSubscriptionsQueryAdapter({
    potentialSubscribers: discussion.potentialSubscribers ?? [],
    subscriptionList: discussion.subscriptionList,
    resourceName: "discussion",
    type: entity.type,
    onRefresh: refresh,
  });

  return (
    <SpaceDiscussionPage
      {...pageProps}
      reactions={{ ...reactions, size: 24, canAddReaction: discussion.permissions.canComment }}
      comments={comments ?? undefined}
      subscriptions={
        discussion.potentialSubscribers && discussion.subscriptionList
          ? { ...subscriptions, isCurrentUserSubscribed, canEditSubscribers: discussion.permissions.canEdit }
          : undefined
      }
    />
  );
}
