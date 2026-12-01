import * as Pages from "@/components/Pages";
import * as Paper from "@/components/PaperContainer";
import * as Goals from "@/models/goals";
import { PageModule } from "@/routes/types";
import * as React from "react";
import { useTranslation } from "react-i18next";
import { useNavigate } from "react-router";

import { GoalSubpageNavigation } from "@/features/goals/GoalSubpageNavigation";
import { useRichEditorHandlers } from "@/hooks/useRichEditorHandlers";
import { DimmedLink, Forms, emptyContent, isContentEmpty } from "turboui";

import { loader, useLoadedData } from "../GoalDiscussionPage/loader";

import { usePaths } from "@/routes/paths";
export default { name: "GoalDiscussionEditPage", loader, Page } as PageModule;

function Page() {
  const { t } = useTranslation();
  const paths = usePaths();
  const { discussion, goal } = useLoadedData();
  const form = useForm({ discussion, goal });
  const richTextHandlers = useRichEditorHandlers({ scope: { type: "goal", id: goal.id } });

  return (
    <Pages.Page title={[t("New Discussion"), goal.name]}>
      <Paper.Root>
        <GoalSubpageNavigation goal={goal} />

        <Paper.Body>
          <Forms.Form form={form}>
            <Forms.FieldGroup>
              <div>
                <Forms.TitleInput
                  field="title"
                  placeholder={t("Title...")}
                  autoFocus
                  testId="discussion-title"
                  errorMessage={t("Please add a title")}
                />
                <div className="mt-2 border-y border-stroke-base text-content-base font-medium">
                  <Forms.RichTextArea
                    field="message"
                    richTextHandlers={richTextHandlers}
                    placeholder={t("Start a new discussion...")}
                    hideBorder
                    height="min-h-[350px]"
                    fontSize="text-lg"
                    horizontalPadding="px-0"
                    verticalPadding="py-2"
                  />
                </div>
              </div>
            </Forms.FieldGroup>

            <Forms.FormError message={t("Fill out all the required fields")} className="mt-4" />

            <div className="flex items-center gap-4 mt-4">
              <Forms.Submit saveText={t("Save")} buttonSize="base" testId="save" containerClassName="mt-0" />
              <DimmedLink to={paths.goalDiscussionPath(discussion.id)}>{t("Cancel")}</DimmedLink>
            </div>
          </Forms.Form>
        </Paper.Body>
      </Paper.Root>
    </Pages.Page>
  );
}

type FormValues = {
  title: string;
  message: any;
};

function useForm({ discussion, goal }: ReturnType<typeof useLoadedData>) {
  const { t } = useTranslation();
  const paths = usePaths();
  const navigate = useNavigate();
  const edit = Goals.useEditGoalDiscussion(goal.id);
  const initialMessage = discussion.body ? JSON.parse(discussion.body) : emptyContent();

  const form = Forms.useForm<FormValues>({
    fields: {
      title: discussion.title || "",
      message: initialMessage,
    },
    validate: (addError) => {
      if (isContentEmpty(form.values.message)) {
        addError("message", t("Body is required"));
      }
    },
    submit: async () => {
      await edit.mutateAsync({
        discussionId: discussion.id,
        title: form.values.title,
        message: JSON.stringify(form.values.message),
      });

      navigate(paths.goalDiscussionPath(discussion.id));
    },
  });

  return form;
}
