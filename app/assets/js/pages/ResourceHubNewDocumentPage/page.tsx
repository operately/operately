import React from "react";
import { useTranslation } from "react-i18next";
import { useNavigate } from "react-router";

import { resourceHubLandingPath, useCreateDocument } from "@/models/resourceHubs";
import { useDocumentRecovery } from "@/models/resourceHubs/useDocumentRecovery";
import { useRichEditorHandlers } from "@/hooks/useRichEditorHandlers";
import { useSubscriptionsAdapter } from "@/models/subscriptions";
import { usePaths } from "@/routes/paths";
import { assertPresent } from "@/utils/assertions";
import { NewDocumentPage, showErrorToast } from "turboui";

import { useLoadedData } from "./loader";
import { buildNewDocumentPageNavigation } from "./navigation";

export function Page() {
  const { t } = useTranslation();
  const { resourceHub, folder } = useLoadedData();
  const recovery = useDocumentRecovery({ resourceHubId: resourceHub.id, folderId: folder?.id }, "new");
  const paths = usePaths();
  const navigate = useNavigate();
  const { mutateAsync: post } = useCreateDocument();

  assertPresent(resourceHub.potentialSubscribers, "potentialSubscribers must be present in resourceHub");

  const subscriptionsState = useSubscriptionsAdapter(resourceHub.potentialSubscribers, {
    ignoreMe: true,
    resourceHubName: resourceHub.name,
  });

  const richTextHandlers = useRichEditorHandlers({ scope: { type: "resource_hub", id: resourceHub.id! } });
  const cancelLink = folder ? paths.resourceHubFolderPath(folder.id!) : resourceHubLandingPath(paths, resourceHub);

  async function handleSubmit(values: NewDocumentPage.Values, meta: { isDraft: boolean }) {
    try {
      const res = await post({
        resourceHubId: resourceHub.id,
        folderId: folder?.id,
        name: values.title,
        content: JSON.stringify(values.content),
        sendNotificationsToEveryone: subscriptionsState.notifyEveryone,
        subscriberIds: subscriptionsState.currentSubscribersList,
        postAsDraft: meta.isDraft,
      });
      const document: unknown = res.document;
      if (!document || typeof document !== "object" || !("id" in document) || typeof document.id !== "string") {
        throw new Error("Created document is missing its id");
      }
      navigate(paths.resourceHubDocumentPath(document.id));
      return true;
    } catch {
      showErrorToast(t("Document not created"), t("Check the form and try again."));
      return false;
    }
  }

  if (!recovery) return null;

  return (
    <NewDocumentPage
      key={recovery.key}
      recovery={recovery}
      onDiscard={() => navigate(cancelLink)}
      pageTitle={t("New Document")}
      navigation={buildNewDocumentPageNavigation(resourceHub, folder, paths)}
      testId="resource-hub-new-document-page"
      richTextHandlers={richTextHandlers}
      cancelLink={cancelLink}
      subscriptions={{
        subscribers: subscriptionsState.subscribers,
        selectedSubscribers: subscriptionsState.selectedSubscribers,
        onSelectedSubscribersChange: subscriptionsState.onSelectedSubscribersChange,
        subscriptionType: subscriptionsState.subscriptionType,
        onSubscriptionTypeChange: subscriptionsState.onSubscriptionTypeChange,
        alwaysNotify: subscriptionsState.alwaysNotify,
        allSubscribersLabel: subscriptionsState.allSubscribersLabel,
      }}
      onSubmit={handleSubmit}
    />
  );
}
