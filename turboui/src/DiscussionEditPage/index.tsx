import React from "react";
import { useTranslation } from "react-i18next";
import { GhostButton } from "../Button";
import { DiscussionFields, useDiscussionForm, type DiscussionFormProps } from "../DiscussionForm";
import * as Forms from "../Forms";
import { DimmedLink } from "../Link";
import { Page } from "../Page";
import { PageFooter } from "../Page/PageFooter";
import { emptyContent } from "../RichContent/contentOps";
import { ScheduleFlowControls } from "../SchedulePosting";
import { SubscribersSelector } from "../Subscriptions";
import type { Discussion } from "../ApiTypes";

export namespace DiscussionEditPage {
  export interface Props extends DiscussionFormProps {
    discussion: Pick<Discussion, "title" | "body" | "state">;
    subscriptions?: SubscribersSelector.Props;
  }
}

export function DiscussionEditPage(props: DiscussionEditPage.Props) {
  const { t } = useTranslation();
  const { discussion, scheduleFlow } = props;
  const form = useDiscussionForm(
    { title: discussion.title, message: discussion.body ? JSON.parse(discussion.body) : emptyContent() },
    props,
  );
  const isPublished = discussion.state === "published";
  const isScheduled = discussion.state === "scheduled";
  const busy = form.state !== "idle";

  return (
    <Page title={props.pageTitle} navigation={props.navigation} testId="discussion-edit-page">
      <Forms.Form form={form} preventSubmitOnEnter={!isPublished}>
        <DiscussionFields richTextHandlers={props.richTextHandlers} placeholder={t("Write here...")} />
        <PageFooter className="px-6 py-6 sm:px-12 sm:py-10">
          {isPublished && props.subscriptions && (
            <div className="mb-6">
              <SubscribersSelector {...props.subscriptions} />
            </div>
          )}
          {isPublished ? (
            <Forms.Submit saveText={t("Save")} buttonSize="base" testId="post-discussion" containerClassName="mt-0" />
          ) : (
            <ScheduleFlowControls
              scheduleFlow={scheduleFlow}
              formattedTimePreferences={props.formattedTimePreferences}
              primaryLabel={t("Publish Now")}
              scheduledPrimaryLabel={isScheduled ? t("Save Changes") : undefined}
              modalTitle={t("Schedule Discussion")}
              testId="publish-now"
              onPrimaryClick={() => form.actions.submit(scheduleFlow.isScheduledLocally ? "scheduled" : "published")}
              loading={busy}
              showScheduleOption={!isScheduled}
              options={
                isScheduled
                  ? [
                      {
                        label: t("Publish now"),
                        action: () => form.actions.submit("published"),
                        testId: "publish-now-option",
                      },
                      {
                        label: t("Save as draft"),
                        action: () => form.actions.submit("draft"),
                        testId: "save-as-draft-option",
                      },
                    ]
                  : []
              }
              secondaryAction={
                !isScheduled && (
                  <GhostButton disabled={busy} onClick={() => form.actions.submit("draft")} testId="save-changes">
                    {!scheduleFlow.isScheduledLocally ? t("Save Changes") : t("Save as draft")}
                  </GhostButton>
                )
              }
            />
          )}
          <DimmedLink to={props.cancelPath} className="inline-block mt-4">
            {t("Cancel")}
          </DimmedLink>
        </PageFooter>
      </Forms.Form>
    </Page>
  );
}
