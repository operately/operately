import React from "react";
import { useTranslation } from "react-i18next";
import { GhostButton } from "../Button";
import { DiscardDiscussionDraftModal, type DiscardDiscussionDraftModalProps } from "../DiscardDiscussionDraftModal";
import { DiscussionFields, useDiscussionForm, type DiscussionFormProps } from "../DiscussionForm";
import * as Forms from "../Forms";
import { ActionLink, Link } from "../Link";
import { Page } from "../Page";
import { PageFooter } from "../Page/PageFooter";
import { emptyContent } from "../RichContent/contentOps";
import { ScheduleFlowControls } from "../SchedulePosting";
import { SubscribersSelector } from "../Subscriptions";
import { Trans } from "../Translate";
import type { Discussion } from "../ApiTypes";

export namespace DiscussionEditPage {
  export interface Props extends DiscussionFormProps {
    discussion: Pick<Discussion, "title" | "body" | "state">;
    subscriptions?: SubscribersSelector.Props;
    canPublish?: boolean;
    discardDraft?: Pick<DiscardDiscussionDraftModalProps, "onDiscard" | "onSuccess">;
  }
}

export function DiscussionEditPage(props: DiscussionEditPage.Props) {
  const { t } = useTranslation();
  const { discussion, scheduleFlow } = props;
  const [discardOpen, setDiscardOpen] = React.useState(false);
  const form = useDiscussionForm(
    { title: discussion.title, message: discussion.body ? JSON.parse(discussion.body) : emptyContent() },
    props,
    discussion.state,
  );
  const isPublished = discussion.state === "published";
  const isScheduled = discussion.state === "scheduled";
  const showScheduleControls = !isPublished && props.canPublish !== false;
  const discardDraft = isPublished ? undefined : props.discardDraft;
  const busy = form.state !== "idle";
  const cancelLink = <Link to={props.cancelPath} testId="cancel-edit" className="font-medium" />;

  return (
    <Page title={props.pageTitle} navigation={props.navigation} testId="discussion-edit-page">
      <Forms.Form form={form} preventSubmitOnEnter={!isPublished}>
        <DiscussionFields richTextHandlers={props.richTextHandlers} placeholder={t("Write here...")} />
        <PageFooter className="px-6 py-6 sm:px-12 sm:py-10">
          {isPublished && props.subscriptions && (
            <div className="mb-8">
              <SubscribersSelector {...props.subscriptions} />
            </div>
          )}
          {!showScheduleControls ? (
            <Forms.Submit
              saveText={t("Save Changes")}
              buttonSize="base"
              testId={isPublished ? "post-discussion" : "save-changes"}
              containerClassName="mt-0"
            />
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
          <div className="mt-4">
            {discardDraft ? (
              <Trans
                i18nKey="Or, <cancel>Cancel</cancel> or <discard>Discard draft</discard>"
                components={{
                  cancel: cancelLink,
                  discard: (
                    <ActionLink
                      onClick={() => setDiscardOpen(true)}
                      className="font-medium !text-inherit"
                      underline="hover"
                      testId="discard-draft"
                      disabled={busy}
                    />
                  ),
                }}
              />
            ) : (
              <Trans i18nKey="Or, <cancel>Cancel</cancel>" components={{ cancel: cancelLink }} />
            )}
          </div>
        </PageFooter>
      </Forms.Form>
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
