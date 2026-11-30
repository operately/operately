import * as Pages from "@/components/Pages";
import * as Paper from "@/components/PaperContainer";
import * as Projects from "@/models/projects";
import * as React from "react";
import { useTranslation } from "react-i18next";

import { assertPresent } from "@/utils/assertions";

import { useRichEditorHandlers } from "@/hooks/useRichEditorHandlers";
import { DimmedLink, Forms, SubscribersSelector, emptyContent, isContentEmpty } from "turboui";
import { useSubscriptionsAdapter, SubscriptionsState } from "@/models/subscriptions";
import { usePaths } from "../../routes/paths";

import { useNavigate } from "react-router";
import { useLoadedData } from "./loader";

export function Page() {
  const { t } = useTranslation();
  const { discussion } = useLoadedData();

  assertPresent(discussion.project, "project must be present in discussion");

  return (
    <Pages.Page title={[t("Edit"), discussion.title, discussion.project.name]}>
      <Paper.Root>
        <Nav />
        <Paper.Body>
          <Form />
        </Paper.Body>
      </Paper.Root>
    </Pages.Page>
  );
}

function Nav() {
  const paths = usePaths();
  const { discussion } = useLoadedData();

  const items: Paper.NavigationItem[] = [];
  if (discussion.space) {
    items.push({ to: paths.spacePath(discussion.space.id), label: discussion.space.name });
  }
  if (discussion.project) {
    items.push({ to: paths.projectPath(discussion.project.id), label: discussion.project.name });
  }
  return <Paper.Navigation items={items} />;
}

function Form() {
  const { t } = useTranslation();
  const { discussion } = useLoadedData();
  const paths = usePaths();

  assertPresent(discussion.potentialSubscribers, "potentialSubscribers must be present in discussion");
  assertPresent(discussion.project, "project must be present in discussion");

  const subscriptionsState = useSubscriptionsAdapter(discussion.potentialSubscribers, {
    ignoreMe: true,
    notifyPrioritySubscribers: true,
    spaceName: discussion.project.name,
  });

  const form = useForm({ discussion, subscriptionsState });
  const richTextHandlers = useRichEditorHandlers({ scope: { type: "project", id: discussion.project.id } });

  return (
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
              placeholder={t("Write here...")}
              hideBorder
              height="min-h-[350px]"
              fontSize="text-lg"
              horizontalPadding="px-0"
              verticalPadding="py-2"
            />
          </div>
        </div>
      </Forms.FieldGroup>

      <div className="my-10">
        <SubscribersSelector {...subscriptionsState} />
      </div>

      <Forms.FormError message={t("Fill out all the required fields")} className="mt-4" />

      <div className="flex items-center gap-4 mt-4">
        <Forms.Submit saveText={t("Save")} buttonSize="base" testId="post-discussion" containerClassName="mt-0" />
        <DimmedLink to={paths.projectDiscussionPath(discussion.id)}>{t("Cancel")}</DimmedLink>
      </div>
    </Forms.Form>
  );
}

type FormValues = {
  title: string;
  message: any;
};

interface UseFormProps {
  discussion: Projects.Discussion;
  subscriptionsState: SubscriptionsState;
}

function useForm({ discussion, subscriptionsState }: UseFormProps) {
  const { t } = useTranslation();
  const paths = usePaths();
  const navigate = useNavigate();
  const updateDiscussion = Projects.useUpdateProjectDiscussion();

  const form = Forms.useForm<FormValues>({
    fields: {
      title: discussion.title,
      message: discussion.body ? JSON.parse(discussion.body) : emptyContent(),
    },
    validate: (addError) => {
      if (isContentEmpty(form.values.message)) {
        addError("message", t("Body is required"));
      }
    },
    submit: async () => {
      const res = await updateDiscussion.mutateAsync({
        id: discussion.id,
        title: form.values.title,
        message: JSON.stringify(form.values.message),
        subscriberIds: subscriptionsState.currentSubscribersList,
      });

      navigate(paths.projectDiscussionPath(res.discussion.id));
    },
  });

  return form;
}
