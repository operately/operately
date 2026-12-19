import type { DocumentRecovery } from "../DocumentEditPage/RecoverySession";
import { useRecovery, DocumentAutosave } from "../DocumentEditPage/DocumentRecovery";
import { Trans, useTranslation } from "react-i18next";
import React from "react";

import { ActionLink, Link } from "../Link";
import { Page } from "../Page";
import { PageFooter } from "../Page/PageFooter";
import type { Navigation } from "../Page/Navigation";
import * as Forms from "../Forms";
import { emptyContent } from "../RichContent/contentOps";
import { isContentEmpty } from "../RichContent";
import type { RichEditorHandlers } from "../RichEditor/useEditor";
import { Spacer } from "../Spacer";
import { SubscribersSelector } from "../Subscriptions";

export namespace NewDocumentPage {
  export interface Values extends Record<string, unknown> {
    title: string;
    content: unknown;
  }

  export interface BaseProps {
    pageTitle: Page.Props["title"];
    navigation: Navigation.Item[];
    testId?: string;
    richTextHandlers: RichEditorHandlers;
    cancelLink: string;
    recovery?: DocumentRecovery;
    onDiscard?: () => void;
    submitLabel?: string;
    onSubmit: (values: Values, meta: { isDraft: boolean }) => Promise<boolean>;
  }

  type WithSubscriptions = {
    subscriptions: SubscribersSelector.Props;
    hideSubscriptions?: never;
  };

  type WithoutSubscriptions = {
    hideSubscriptions: true;
    subscriptions?: never;
  };

  type WithDraftActions = {
    hideDraftActions?: never;
  };

  type WithoutDraftActions = {
    hideDraftActions: true;
  };

  export type Props = BaseProps & (WithSubscriptions | WithoutSubscriptions) & (WithDraftActions | WithoutDraftActions);
}

export function NewDocumentPage(props: NewDocumentPage.Props) {
  const { t } = useTranslation();
  const recovery = useRecovery(props.recovery, {
    title: "",
    content: emptyContent(),
  });
  const form = Forms.useForm<NewDocumentPage.Values>({
    fields: recovery.fields,
    validate: (addError) => {
      if (!form.values.title.trim()) {
        addError("title", t("Title is required"));
      }
      if (isContentEmpty(form.values.content)) {
        addError("content", t("Content is required"));
      }
    },
    submit: async (isDraft?: boolean) => {
      const saved = await props.onSubmit(form.values, { isDraft: Boolean(isDraft) });
      if (saved) recovery.session?.submitted(form.values);
      return saved;
    },
  });

  const prompt = recovery.prompt(form);

  return (
    <Page
      title={props.pageTitle}
      size="medium"
      navigation={props.navigation}
      testId={props.testId ?? "new-document-page"}
    >
      {prompt}
      <Forms.Form form={form}>
        <div className="px-12 py-10">
          {!prompt && recovery.session && <DocumentAutosave session={recovery.session} />}
          <Forms.FieldGroup>
            <Forms.TitleInput readonly={!!prompt} field="title" placeholder={t("Title...")} autoFocus />

            <Forms.RichTextArea
              readonly={!!prompt}
              localDraftKey={props.recovery ? null : undefined}
              field="content"
              richTextHandlers={props.richTextHandlers}
              placeholder={t("Write here...")}
              hideBorder
              showToolbarTopBorder
              fontSize="text-lg"
              fontWeight="font-normal"
              horizontalPadding="px-0"
              verticalPadding="pt-2"
            />
          </Forms.FieldGroup>
        </div>

        {!prompt && (
          <PageFooter className="px-12 py-10">
            <Spacer size={4} />
            {!props.hideSubscriptions && <SubscribersSelector {...props.subscriptions} />}

            <FormActions
              submitLabel={props.submitLabel ?? t("Create document")}
              cancelLink={props.cancelLink}
              onDiscard={
                props.onDiscard && recovery.session
                  ? () => {
                      recovery.session?.discard();
                      props.onDiscard?.();
                    }
                  : undefined
              }
              hideDraftActions={Boolean(props.hideDraftActions)}
            />
          </PageFooter>
        )}
      </Forms.Form>
    </Page>
  );
}

function FormActions({
  submitLabel,
  cancelLink,
  onDiscard,
  hideDraftActions,
}: {
  submitLabel: string;
  cancelLink: string;
  onDiscard?: () => void;
  hideDraftActions: boolean;
}) {
  const { t } = useTranslation();
  const form = Forms.useFormContext();

  return (
    <div>
      <div className="flex items-center justify-start gap-4 mt-8">
        <Forms.SubmitButton
          name="submit"
          text={submitLabel}
          buttonSize="base"
          primary
          onClick={() => form.actions.submit(false)}
        />
        {!hideDraftActions && (
          <Forms.SubmitButton
            name="save-as-draft"
            text={t("Save as draft")}
            buttonSize="base"
            onClick={() => form.actions.submit(true)}
          />
        )}
      </div>

      <div className="mt-4">
        <Trans
          i18nKey="Or, <discard>Discard this document</discard>"
          components={{
            discard: onDiscard ? (
              <ActionLink onClick={onDiscard} testId="discard" className="font-medium" />
            ) : (
              <Link to={cancelLink} testId="discard" className="font-medium" />
            ),
          }}
        />
      </div>
    </div>
  );
}
