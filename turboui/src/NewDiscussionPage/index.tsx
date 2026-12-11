import React from "react";
import { useTranslation } from "react-i18next";
import { GhostButton } from "../Button";
import { DiscussionFields, useDiscussionForm, type DiscussionFormProps } from "../DiscussionForm";
import * as Forms from "../Forms";
import { Link } from "../Link";
import { Page } from "../Page";
import { PageFooter } from "../Page/PageFooter";
import { emptyContent } from "../RichContent/contentOps";
import { ScheduleFlowControls } from "../SchedulePosting";
import { SubscribersSelector } from "../Subscriptions";
import { Trans } from "../Translate";

export namespace NewDiscussionPage {
  export interface Props extends DiscussionFormProps {
    subscribers: SubscribersSelector.Props;
  }
}

export function NewDiscussionPage(props: NewDiscussionPage.Props) {
  const { t } = useTranslation();
  const form = useDiscussionForm({ title: "", message: emptyContent() }, props);
  const busy = form.state !== "idle";

  return (
    <Page title={props.pageTitle} navigation={props.navigation} testId="new-discussion-page">
      <Forms.Form form={form} preventSubmitOnEnter>
        <DiscussionFields richTextHandlers={props.richTextHandlers} placeholder={t("Start a new discussion...")} />
        <PageFooter className="px-6 py-6 sm:px-12 sm:py-10">
          <SubscribersSelector {...props.subscribers} />
          <div className="mt-8">
            <ScheduleFlowControls
              scheduleFlow={props.scheduleFlow}
              formattedTimePreferences={props.formattedTimePreferences}
              primaryLabel={t("Post Discussion")}
              modalTitle={t("Schedule Discussion")}
              testId="post-discussion"
              onPrimaryClick={() =>
                form.actions.submit(props.scheduleFlow.isScheduledLocally ? "scheduled" : "published")
              }
              loading={busy}
              secondaryAction={
                <GhostButton disabled={busy} onClick={() => form.actions.submit("draft")} testId="save-as-draft">
                  {t("Save as draft")}
                </GhostButton>
              }
            />
          </div>
          <div className="mt-4">
            <Trans
              i18nKey="Or, <cancel>Cancel</cancel>"
              components={{
                cancel: <Link to={props.cancelPath} testId="cancel-new-discussion" className="font-medium" />,
              }}
            />
          </div>
        </PageFooter>
      </Forms.Form>
    </Page>
  );
}
