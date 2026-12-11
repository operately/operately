import React from "react";
import { useTranslation } from "react-i18next";
import type { DiscussionState } from "../ApiTypes";
import type { FormattedTimePreferences } from "../FormattedTime";
import * as Forms from "../Forms";
import type { Page } from "../Page";
import type { Navigation } from "../Page/Navigation";
import { isContentEmpty } from "../RichContent";
import type { RichEditorHandlers } from "../RichEditor/useEditor";
import type { ScheduleFlowState } from "../SchedulePosting";
import { showErrorToast } from "../Toasts";

type Values = { title: string; message: unknown };

export interface DiscussionFormProps {
  pageTitle: Page.Props["title"];
  navigation: Navigation.Item[];
  richTextHandlers: RichEditorHandlers;
  formattedTimePreferences: FormattedTimePreferences;
  scheduleFlow: ScheduleFlowState;
  cancelPath: string;
  onSubmit: (values: Values & { state?: DiscussionState; scheduledAt?: string }) => Promise<void>;
}

export function useDiscussionForm(
  fields: Values,
  { onSubmit, scheduleFlow }: DiscussionFormProps,
  currentState?: DiscussionState,
) {
  const { t } = useTranslation();
  const form = Forms.useForm({
    fields,
    submit: async (state?: DiscussionState) => {
      if ((state ?? currentState) !== "draft" && isContentEmpty(form.values.message)) {
        form.actions.addErrors({ message: t("Body is required") });
        return false;
      }
      await onSubmit({
        ...form.values,
        state,
        scheduledAt: state === "scheduled" ? scheduleFlow.scheduledAt?.toISOString() : undefined,
      });
      return true;
    },
    onError: () => showErrorToast(t("Error"), t("Something went wrong. Please try again.")),
  });
  return form;
}

export function DiscussionFields({
  richTextHandlers,
  placeholder,
}: {
  richTextHandlers: RichEditorHandlers;
  placeholder: string;
}) {
  const { t } = useTranslation();
  return (
    <div className="px-6 py-6 sm:px-12 sm:py-10">
      <Forms.FieldGroup>
        <div>
          <Forms.TitleInput
            field="title"
            placeholder={t("Title...")}
            autoFocus
            testId="discussion-title"
            errorMessage={t("Please add a title")}
          />
          <Forms.RichTextArea
            field="message"
            richTextHandlers={richTextHandlers}
            placeholder={placeholder}
            hideBorder
            height="min-h-[350px]"
            fontSize="text-lg"
            horizontalPadding="px-1"
            verticalPadding="py-2"
          />
        </div>
      </Forms.FieldGroup>
      <Forms.FormError message={t("Fill out all the required fields")} className="mt-4" />
    </div>
  );
}
