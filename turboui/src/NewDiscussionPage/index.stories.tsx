import React, { useState } from "react";
import type { Meta, StoryObj } from "@storybook/react-vite";
import { NewDiscussionPage } from ".";
import { defaultFormattedTimePreferences } from "../FormattedTime/types";
import { useScheduleFlowState } from "../SchedulePosting";
import { SubscribersSelector } from "../Subscriptions";
import { asSubscriber, genPeople } from "../utils/storybook/genPeople";
import { createMockRichEditorHandlers } from "../utils/storybook/richEditor";

const subscribers = genPeople(4).map((person) => asSubscriber(person, { isSubscribed: false }));

function NewDiscussionStory() {
  const scheduleFlow = useScheduleFlowState();
  const [selectedSubscribers, setSelectedSubscribers] = useState<SubscribersSelector.Subscriber[]>([]);
  const [subscriptionType, setSubscriptionType] = useState(SubscribersSelector.SubscriptionOption.ALL);
  return (
    <NewDiscussionPage
      pageTitle="New Discussion"
      navigation={[
        { to: "/projects/launch", label: "Launch" },
        { to: "/projects/launch?tab=discussions", label: "Discussions" },
      ]}
      subscribers={{
        subscribers,
        selectedSubscribers,
        onSelectedSubscribersChange: setSelectedSubscribers,
        subscriptionType,
        onSubscriptionTypeChange: setSubscriptionType,
        alwaysNotify: [],
        allSubscribersLabel: "Everyone on Launch",
      }}
      scheduleFlow={scheduleFlow}
      formattedTimePreferences={defaultFormattedTimePreferences}
      richTextHandlers={createMockRichEditorHandlers()}
      cancelPath="/projects/launch?tab=discussions"
      onSubmit={async (values) => console.log("Submit discussion", values)}
    />
  );
}

const meta = {
  title: "Pages/NewDiscussionPage",
  component: NewDiscussionStory,
  parameters: { layout: "fullscreen" },
} satisfies Meta<typeof NewDiscussionStory>;

export default meta;

export const Default: StoryObj<typeof meta> = {};
