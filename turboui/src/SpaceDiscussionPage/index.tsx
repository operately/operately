import React from "react";
import { useTranslation } from "react-i18next";

import type { Discussion } from "../ApiTypes";
import type { CommentSectionProps } from "../CommentSection";
import { DiscardDiscussionDraftModal, type DiscardDiscussionDraftModalProps } from "../DiscardDiscussionDraftModal";
import type { FormattedTimePreferences } from "../FormattedTime";
import { IconTrash } from "../icons";
import { OngoingDraftActions } from "../OngoingDraftActions";
import { Page } from "../Page";
import { ReadingContent } from "../Page/ReadingContent";
import { Reactions } from "../Reactions";
import RichContent from "../RichContent";
import type { TaskListInteraction } from "../RichEditor/taskLists";
import type { MentionedPersonLookupFn } from "../RichEditor/useEditor";
import type { CurrentSubscriptions } from "../Subscriptions";
import { displayDate } from "../utils/drafts";

export namespace SpaceDiscussionPage {
  export interface Props {
    discussion: Pick<
      Discussion,
      "title" | "author" | "state" | "body" | "insertedAt" | "updatedAt" | "publishedAt" | "scheduledAt"
    >;
    navigation: Page.Props["navigation"];
    options?: Page.Option[];
    draftActions?: Pick<OngoingDraftActions.Props, "editPath" | "onPublish">;
    discardDraft?: Pick<DiscardDiscussionDraftModalProps, "onDiscard" | "onSuccess">;
    reactions?: Reactions.Props;
    comments?: CommentSectionProps;
    subscriptions?: CurrentSubscriptions.Props;
    taskList: TaskListInteraction;
    mentionedPersonLookup: MentionedPersonLookupFn;
    formattedTimePreferences: FormattedTimePreferences;
  }
}

export function SpaceDiscussionPage(props: SpaceDiscussionPage.Props) {
  const { t } = useTranslation();
  const [discardOpen, setDiscardOpen] = React.useState(false);
  const { discussion, formattedTimePreferences } = props;
  const { state } = discussion;
  const published = state === "published";
  const discardDraft = published ? undefined : props.discardDraft;
  const options = [...(props.options ?? [])];

  if (discardDraft) {
    options.push({
      type: "action",
      icon: IconTrash,
      label: t("Discard draft"),
      testId: "discard-draft",
      onClick: () => setDiscardOpen(true),
    });
  }

  return (
    <Page
      title={discussion.title}
      size="medium"
      navigation={props.navigation}
      options={options}
      testId="discussion-page"
    >
      <div className="min-h-[600px] px-12 py-10 lg:px-28">
        {!published && props.draftActions && (
          <OngoingDraftActions
            {...props.draftActions}
            state={state}
            updatedAt={discussion.updatedAt}
            scheduledAt={discussion.scheduledAt}
            formattedTimePreferences={formattedTimePreferences}
          />
        )}

        <ReadingContent
          title={{
            title: discussion.title,
            author: discussion.author ?? null,
            state,
            publishedAt: displayDate(discussion),
            scheduledAt: discussion.scheduledAt,
            formattedTimePreferences,
          }}
          reactions={
            published && props.reactions ? (
              <div data-test-id="discussion-reactions">
                <Reactions {...props.reactions} />
              </div>
            ) : undefined
          }
          comments={published ? props.comments : undefined}
          subscriptions={published ? props.subscriptions : undefined}
        >
          <RichContent
            content={discussion.body ?? null}
            className="text-md sm:text-lg"
            mentionedPersonLookup={props.mentionedPersonLookup}
            taskList={props.taskList}
            parseContent
          />
        </ReadingContent>
      </div>

      {discardDraft && discardOpen && (
        <DiscardDiscussionDraftModal
          isOpen
          onClose={() => setDiscardOpen(false)}
          onDiscard={discardDraft.onDiscard}
          onSuccess={() => {
            setDiscardOpen(false);
            discardDraft.onSuccess();
          }}
        />
      )}
    </Page>
  );
}
