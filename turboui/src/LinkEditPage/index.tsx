import { useTranslation } from "react-i18next";
import React from "react";
import { useNavigate } from "react-router";

import { Page } from "../Page";
import * as Forms from "../Forms";
import { areRichTextObjectsEqual } from "../RichContent/contentOps";
import { isValidURL } from "../utils/url";

import type { LinkEditPage as LinkEditPageNS } from "./types";

export function LinkEditPage(props: LinkEditPageNS.Props) {
  const { t } = useTranslation();
  const navigate = useNavigate();

  const form = Forms.useForm<LinkEditPageNS.Values>({
    fields: {
      title: props.initialTitle,
      url: props.initialUrl,
      description: props.initialDescription,
    },
    validate: (addError) => {
      if (!form.values.title.trim()) {
        addError("title", t("Title is required"));
      }
      if (!form.values.url.trim()) {
        addError("url", t("Link is required"));
      }
      if (!isValidURL(form.values.url)) {
        addError("url", t("Invalid link"));
      }
    },
    cancel: () => navigate(props.cancelLink),
    submit: () => {
      const contentChanged = hasContentChanged(
        props.initialTitle,
        props.initialUrl,
        props.initialDescription,
        form.values,
      );
      return props.onSubmit(form.values, { contentChanged });
    },
  });

  return (
    <Page title={props.pageTitle} size="medium" navigation={props.navigation} testId={props.testId ?? "link-edit-page"}>
      <Forms.Form form={form}>
        <div className="px-12 py-10">
          <Forms.FieldGroup>
            <Forms.TextInput
              autoFocus
              label={t("What do you want to call this link?")}
              placeholder={t("Type the title of this link")}
              field="title"
            />

            <Forms.TextInput
              label={t("Paste the link")}
              placeholder={t("eg. https://www.example.com/file/8430762")}
              field="url"
            />

            <Forms.RichTextArea
              label={t("Notes (optional)")}
              field="description"
              rebaseLocalDraftOnSave
              richTextHandlers={props.richTextHandlers}
              placeholder={t("Add any notes here...")}
            />
          </Forms.FieldGroup>

          <Forms.Submit saveText={props.submitLabel ?? t("Save")} buttonSize="base" />
        </div>
      </Forms.Form>
    </Page>
  );
}

function hasContentChanged(
  initialTitle: string,
  initialUrl: string,
  initialDescription: unknown,
  values: LinkEditPageNS.Values,
) {
  if (initialTitle !== values.title) return true;
  if (initialUrl !== values.url) return true;
  if (!areRichTextObjectsEqual(initialDescription, values.description)) return true;
  return false;
}
