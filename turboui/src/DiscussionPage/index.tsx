import { useTranslation } from "react-i18next";
import React from "react";

import { Avatar } from "../Avatar";
import { CurrentSubscriptions } from "../Subscriptions";
import { Reactions } from "../Reactions";
import { CommentSection } from "../CommentSection";
import type { CommentSectionProps } from "../CommentSection";
import { Page } from "../Page";
import type { Navigation } from "../Page/Navigation";
import RichContent from "../RichContent";
import FormattedTime, { type FormattedTimePreferences } from "../FormattedTime";
import type { PersonField } from "../PersonField";
import type { RichTextHandlers } from "../RichContent/types";
import { OngoingDraftActions } from "../OngoingDraftActions";
import { DiscardDiscussionDraftModal } from "../DiscardDiscussionDraftModal";
import { IconEdit, IconTrash } from "../icons";
import { Trans } from "../Translate";

export namespace DiscussionPage {
  export interface Props {
    testId: string;
    pageTitle: Page.Props["title"];
    navigation: Navigation.Item[];
    discussion: {
      title: string;
      body: unknown;
      author: PersonField.Person | null;
      insertedAt: Date;
    };
    editLink?: string;
    editOption: Pick<Page.Option, "testId" | "keepOutsideOnBigScreen">;
    draft?: Pick<OngoingDraftActions.Props, "state" | "updatedAt" | "scheduledAt" | "publishing" | "onPublish"> & {
      onDiscard?: () => Promise<void>;
    };
    reactions?: Reactions.Props;
    comments?: CommentSectionProps;
    subscriptions?: CurrentSubscriptions.Props;
    richTextHandlers: RichTextHandlers;
    formattedTimePreferences: FormattedTimePreferences;
  }
}

export function DiscussionPage(props: DiscussionPage.Props) {
  const { t } = useTranslation();
  const [discardOpen, setDiscardOpen] = React.useState(false);
  const date = (
    <FormattedTime {...props.formattedTimePreferences} time={props.discussion.insertedAt} format="long-date" />
  );
  const options: Page.Option[] = [];
  if (props.draft?.onDiscard) {
    options.push({
      type: "action",
      icon: IconTrash,
      label: t("Discard draft"),
      testId: "discard-draft",
      onClick: () => setDiscardOpen(true),
    });
  }
  if (!props.draft && props.editLink) {
    options.push({ type: "link", icon: IconEdit, label: t("Edit"), link: props.editLink, ...props.editOption });
  }

  return (
    <Page title={props.pageTitle} navigation={props.navigation} options={options} testId={props.testId}>
      <main className="px-8 py-6 sm:px-10 sm:py-8">
        {props.draft && (
          <OngoingDraftActions
            {...props.draft}
            editPath={props.editLink}
            canShare={false}
            formattedTimePreferences={props.formattedTimePreferences}
          />
        )}
        {props.draft?.onDiscard && discardOpen && (
          <DiscardDiscussionDraftModal
            isOpen
            onClose={() => setDiscardOpen(false)}
            onDiscard={props.draft.onDiscard}
            onSuccess={() => setDiscardOpen(false)}
          />
        )}

        <div className="flex items-start justify-between gap-4">
          <div className="flex items-center gap-3">
            {props.discussion.author && <Avatar person={props.discussion.author} size={50} />}
            <div>
              <h1 className="text-content-accent text-2xl font-bold leading-tight">{props.discussion.title}</h1>
              <div className="text-content-dimmed">
                {props.discussion.author ? (
                  <Trans
                    i18nKey="<author>{{name}}</author> on <date/>"
                    values={{ name: props.discussion.author.fullName }}
                    components={{ author: <span />, date }}
                  />
                ) : (
                  date
                )}
              </div>
            </div>
          </div>
        </div>

        <div className="my-8">
          <RichContent
            content={props.discussion.body}
            taskList={props.richTextHandlers.taskList}
            mentionedPersonLookup={props.richTextHandlers.mentionedPersonLookup}
          />
        </div>

        {props.reactions && <Reactions {...props.reactions} />}

        {props.comments && (
          <>
            <div className="border-t border-stroke-base mt-8" />
            <div className="mt-8">
              <CommentSection {...props.comments} />
            </div>
          </>
        )}
        {props.subscriptions && (
          <div className="border-t border-stroke-base mt-16 pt-8">
            <CurrentSubscriptions {...props.subscriptions} />
          </div>
        )}
      </main>
    </Page>
  );
}
