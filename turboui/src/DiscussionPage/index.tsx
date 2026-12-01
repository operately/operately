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
import { IconEdit } from "../icons";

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
    reactions?: Reactions.Props;
    comments?: CommentSectionProps;
    subscriptions?: CurrentSubscriptions.Props;
    richTextHandlers: RichTextHandlers;
    formattedTimePreferences: FormattedTimePreferences;
  }
}

export function DiscussionPage(props: DiscussionPage.Props) {
  const { t } = useTranslation();
  const options = React.useMemo<Page.Option[]>(
    () =>
      props.editLink
        ? [
            {
              type: "link",
              icon: IconEdit,
              label: t("Edit discussion"),
              link: props.editLink,
              ...props.editOption,
            },
          ]
        : [],
    [props.editLink, props.editOption],
  );

  return (
    <Page title={props.pageTitle} navigation={props.navigation} options={options} testId={props.testId}>
      <main className="px-8 py-6 sm:px-10 sm:py-8">
        <div className="flex items-start justify-between gap-4">
          <div className="flex items-center gap-3">
            {props.discussion.author && <Avatar person={props.discussion.author} size={50} />}
            <div>
              <h1 className="text-content-accent text-2xl font-bold leading-tight">{props.discussion.title}</h1>
              <div className="inline-flex items-center gap-1 text-content-dimmed">
                {props.discussion.author?.fullName && <span>{props.discussion.author.fullName}</span>}
                {props.discussion.author && <span>{t("on")}</span>}
                <FormattedTime
                  {...props.formattedTimePreferences}
                  time={props.discussion.insertedAt}
                  format="long-date"
                />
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
