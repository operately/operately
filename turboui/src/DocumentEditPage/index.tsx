import { useRecovery, DocumentAutosave } from "../DocumentEditPage/DocumentRecovery";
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

  const recovery = useRecovery(props.recovery, {
    title: props.initialTitle,
    content: props.initialContent,
  });
  const form = Forms.useForm<DocumentEditPageNS.Values>({
    fields: recovery.fields,
    validate: (addError) => {
      if (!form.values.title.trim()) {
        addError("title", t("Title is required"));
      }
      if (isContentEmpty(form.values.content)) {
        addError("content", t("Content is required"));
      }
    },
    cancel: () => navigate(props.cancelLink),
    submit: async (action: "save" | "publish-draft" = "save") => {
      const contentChanged = hasContentChanged(props.initialTitle, props.initialContent, form.values);
      const saved = await props.onSubmit(form.values, { action, contentChanged });
      if (saved) recovery.session?.submitted(form.values);
      return saved;
    },
  });

  function handleDiscard() {
    // Form cancellation resets the fields to the restored copy, which would autosave it again.
    recovery.session?.discard();
    navigate(props.cancelLink);
  }

  const prompt = recovery.prompt(form);

  return (
    <Page
      title={props.pageTitle}
      size="medium"
      navigation={props.navigation}
      testId={props.testId ?? "document-edit-page"}
    >
      {prompt}
      <Forms.Form form={form}>
        <div className="px-12 py-10">
          {!prompt && recovery.session && <DocumentAutosave session={recovery.session} />}
          <Forms.FieldGroup>
            <Forms.TitleInput readonly={!!prompt} field="title" placeholder={t("Title...")} />

            <Forms.RichTextArea
              readonly={!!prompt}
              localDraftKey={props.recovery ? null : undefined}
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

        {!prompt && (
          <PageFooter className="px-12 py-10">
            <Spacer size={4} />
            {!props.hideSubscriptions && <SubscribersSelector {...props.subscriptions} />}

            <FormActions
              hidePublishAction={Boolean(props.hidePublishAction)}
              onDiscard={recovery.session ? handleDiscard : undefined}
            />
          </PageFooter>
        )}
      </Forms.Form>
    </Page>
  );
}

function FormActions({ hidePublishAction, onDiscard }: { hidePublishAction: boolean; onDiscard?: () => void }) {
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
      <Forms.SubmitButton
        name="cancel"
        text={onDiscard ? t("Discard my edits") : t("Cancel")}
        buttonSize="base"
        onClick={onDiscard ?? form.actions.cancel}
      />
    </div>
  );
}

function hasContentChanged(initialTitle: string, initialContent: unknown, values: DocumentEditPageNS.Values) {
  if (initialTitle !== values.title) return true;
  if (!areRichTextObjectsEqual(initialContent, values.content)) return true;
  return false;
}
