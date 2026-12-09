import { useTranslation } from "react-i18next";
import React from "react";
import { useNavigate } from "react-router";

import { Page } from "../Page";
import { PageFooter } from "../Page/PageFooter";
import * as Forms from "../Forms";
import { isContentEmpty } from "../RichContent";
import { areRichTextObjectsEqual } from "../RichContent/contentOps";
import { Spacer } from "../Spacer";
import { SubscribersSelector } from "../Subscriptions";

import type { DocumentEditPage as DocumentEditPageNS } from "./types";

export function DocumentEditPage(props: DocumentEditPageNS.Props) {
  const { t } = useTranslation();
  const navigate = useNavigate();

  const form = Forms.useForm<DocumentEditPageNS.Values>({
    fields: {
      title: props.initialTitle,
      content: props.initialContent,
    },
    validate: (addError) => {
      if (!form.values.title.trim()) {
        addError("title", t("Title is required"));
      }
      if (isContentEmpty(form.values.content)) {
        addError("content", t("Content is required"));
      }
    },
    cancel: () => navigate(props.cancelLink),
    submit: (action: "save" | "publish-draft" = "save") => {
      const contentChanged = hasContentChanged(props.initialTitle, props.initialContent, form.values);
      return props.onSubmit(form.values, { action, contentChanged });
    },
  });

  return (
    <Page
      title={props.pageTitle}
      size="medium"
      navigation={props.navigation}
      testId={props.testId ?? "document-edit-page"}
    >
      <Forms.Form form={form}>
        <div className="px-12 py-10">
          <Forms.FieldGroup>
            <Forms.TitleInput field="title" placeholder={t("Title...")} />

            <Forms.RichTextArea
              field="content"
              rebaseLocalDraftOnSave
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

        <PageFooter className="px-12 py-10">
          <Spacer size={4} />
          {!props.hideSubscriptions && <SubscribersSelector {...props.subscriptions} />}

          <FormActions hidePublishAction={Boolean(props.hidePublishAction)} />
        </PageFooter>
      </Forms.Form>
    </Page>
  );
}

function FormActions({ hidePublishAction }: { hidePublishAction: boolean }) {
  const { t } = useTranslation();
  const form = Forms.useFormContext();

  return (
    <div className="flex items-center justify-start gap-4 mt-8">
      <Forms.SubmitButton
        name="submit"
        text={t("Save Changes")}
        buttonSize="base"
        primary
        onClick={() => form.actions.submit("save")}
      />
      {!hidePublishAction && (
        <Forms.SubmitButton
          name="publish-draft"
          text={t("Publish Now")}
          buttonSize="base"
          onClick={() => form.actions.submit("publish-draft")}
        />
      )}
      <Forms.SubmitButton name="cancel" text={t("Cancel")} buttonSize="base" onClick={() => form.actions.cancel()} />
    </div>
  );
}

function hasContentChanged(initialTitle: string, initialContent: unknown, values: DocumentEditPageNS.Values) {
  if (initialTitle !== values.title) return true;
  if (!areRichTextObjectsEqual(initialContent, values.content)) return true;
  return false;
}
