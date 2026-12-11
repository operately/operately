import type { Discussion } from "@/api";
import { useSubscriptionsAdapter } from "@/models/subscriptions";
import type { SubscribersSelector } from "turboui";

export function useDiscussionEditNotifications(discussion: Pick<Discussion, "state" | "potentialSubscribers">) {
  const subscribers =
    discussion.potentialSubscribers?.filter((subscriber) => subscriber.isSubscribed && subscriber.person) ?? [];
  const state = useSubscriptionsAdapter(subscribers, {
    mode: "edit",
    ignoreMe: true,
    preselectSubscribedPeople: false,
  });
  const subscriptions: SubscribersSelector.Props = { ...state, mode: "edit" };

  return {
    subscriptions: discussion.state === "published" ? subscriptions : undefined,
    editNotificationRecipientIds:
      discussion.state === "published" && !state.notifyEveryone ? state.currentSubscribersList : undefined,
  };
}
