import * as Discussions from "@/models/discussions";
import * as Spaces from "@/models/spaces";

import { Forms, type FormState as FormsFormState, emptyContent } from "turboui";
import { SubscriptionsState, useSubscriptionsAdapter } from "@/models/subscriptions";
import { Subscriber } from "@/models/notifications";
import { usePaths } from "@/routes/paths";
import { useNavigate } from "react-router";
import { useScheduleFlow, type ScheduleFlow } from "@/hooks/useScheduleFlow";

interface UseFormOptions {
  space: Spaces.Space;
  potentialSubscribers?: Subscriber[];
}

type FormValues = {
  title: string;
  body: ReturnType<typeof emptyContent>;
};

type FormAction = "post-message" | "post-draft" | "schedule";

export interface FormState extends FormsFormState<FormValues> {
  space: Spaces.Space;
  subscriptionsState: SubscriptionsState;
  scheduleFlow: ScheduleFlow;
  cancelPath: string;
  postMessage: () => void;
  postAsDraft: () => void;
  postMessageSubmitting: boolean;
  postAsDraftSubmitting: boolean;
  scheduleSubmitting: boolean;
}

export function useForm({ space, potentialSubscribers = [] }: UseFormOptions): FormState {
  const paths = usePaths();
  const navigate = useNavigate();
  const { mutateAsync: post } = Discussions.usePostDiscussion();
  const scheduleFlow = useScheduleFlow();
  const subscriptionsState = useSubscriptionsAdapter(potentialSubscribers, { ignoreMe: true, spaceName: space.name });

  const form = Forms.useForm<FormValues>({
    fields: {
      title: "",
      body: emptyContent(),
    },
    submit: async (action: FormAction = "post-message") => {
      const postAsDraft = action === "post-draft";
      const { discussion } = await post({
        spaceId: space.id,
        title: form.values.title,
        body: JSON.stringify(form.values.body),
        postAsDraft,
        sendNotificationsToEveryone: subscriptionsState.notifyEveryone,
        subscriberIds: subscriptionsState.currentSubscribersList,
        scheduledAt: !postAsDraft && scheduleFlow.isScheduledLocally ? scheduleFlow.scheduledAtIso : undefined,
      });

      navigate(paths.discussionPath(discussion.id));
    },
  });

  const submitWith = (action: FormAction) => {
    form.actions.setTrigger(action);
    form.actions.submit(action);
  };

  const isSubmitting = form.state === "submitting";

  return {
    ...form,
    space,
    subscriptionsState,
    scheduleFlow,
    cancelPath: paths.spaceDiscussionsPath(space.id),
    postMessage: () => submitWith(scheduleFlow.isScheduledLocally ? "schedule" : "post-message"),
    postAsDraft: () => submitWith("post-draft"),
    postMessageSubmitting: isSubmitting && form.trigger === "post-message",
    postAsDraftSubmitting: isSubmitting && form.trigger === "post-draft",
    scheduleSubmitting: isSubmitting && form.trigger === "schedule",
  };
}
