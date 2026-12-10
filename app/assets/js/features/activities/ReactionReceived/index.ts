import type { ActivityContentReactionReceived } from "@/api";
import i18n, { tn } from "@/i18n";
import type { Activity } from "@/models/activities";
import type { ActivityHandler } from "../interfaces";

const ReactionReceived: ActivityHandler = {
  pagePath(paths, activity) {
    return content(activity).path ?? paths.notificationsPath();
  },

  NotificationTitle({ activity }) {
    const { targetType, reactorCount } = content(activity);

    const single = reactorCount === 1;

    switch (targetType) {
      case "message":
        return single
          ? i18n.t("Reacted to your message")
          : tn("{{count}} person reacted to your message", "{{count}} people reacted to your message", reactorCount);
      case "comment":
        return single
          ? i18n.t("Reacted to your comment")
          : tn("{{count}} person reacted to your comment", "{{count}} people reacted to your comment", reactorCount);
      case "goal_update":
        return single
          ? i18n.t("Reacted to your goal check-in")
          : tn(
              "{{count}} person reacted to your goal check-in",
              "{{count}} people reacted to your goal check-in",
              reactorCount,
            );
      case "project_check_in":
        return single
          ? i18n.t("Reacted to your project check-in")
          : tn(
              "{{count}} person reacted to your project check-in",
              "{{count}} people reacted to your project check-in",
              reactorCount,
            );
      case "comment_thread":
        return single
          ? i18n.t("Reacted to your activity")
          : tn("{{count}} person reacted to your activity", "{{count}} people reacted to your activity", reactorCount);
      case "project_retrospective":
        return single
          ? i18n.t("Reacted to your project retrospective")
          : tn(
              "{{count}} person reacted to your project retrospective",
              "{{count}} people reacted to your project retrospective",
              reactorCount,
            );
      case "resource_hub_document":
        return single
          ? i18n.t("Reacted to your document")
          : tn("{{count}} person reacted to your document", "{{count}} people reacted to your document", reactorCount);
      case "resource_hub_file":
        return single
          ? i18n.t("Reacted to your file")
          : tn("{{count}} person reacted to your file", "{{count}} people reacted to your file", reactorCount);
      case "resource_hub_link":
        return single
          ? i18n.t("Reacted to your link")
          : tn("{{count}} person reacted to your link", "{{count}} people reacted to your link", reactorCount);
    }
  },

  NotificationLocation({ activity }) {
    return content(activity).location ?? null;
  },

  pageHtmlTitle() {
    return "";
  },
  PageTitle: unsupportedPage,
  PageContent: unsupportedPage,
  PageOptions: () => null,
  FeedItemTitle: () => null,
  FeedItemContent: () => null,
  feedItemAlignment: () => "items-center",
  hasComments: () => false,
  commentCount: () => 0,
};

function content(activity: Activity): ActivityContentReactionReceived {
  return activity.content as ActivityContentReactionReceived;
}

function unsupportedPage(): never {
  throw new Error("Reaction notifications do not have an activity page");
}

export default ReactionReceived;
