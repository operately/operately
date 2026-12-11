import React, { useState } from "react";
import type { Meta, StoryObj } from "@storybook/react-vite";
import { SubscribersSelector } from "./SubscribersSelector";
import { CurrentSubscriptions } from "./CurrentSubscriptions";
import { asSubscriber, genPeople } from "../utils/storybook/genPeople";

const meta = {
  title: "Components/Subscriptions",
  parameters: {
    layout: "centered",
  },
  decorators: [
    (Story) => (
      <div className="w-full max-w-2xl bg-surface-base p-8 rounded-lg shadow-lg">
        <Story />
      </div>
    ),
  ],
} satisfies Meta;

export default meta;

// Mock data
const mockPeople = genPeople(6);

const mockSubscribers: SubscribersSelector.Subscriber[] = mockPeople.map((person) =>
  asSubscriber(person, { isSubscribed: false }),
);

const mockSubscribedPeople = mockPeople.slice(0, 3).map((person) => asSubscriber(person, { isSubscribed: true }));

const mockPrioritySubscribers = mockPeople
  .slice(0, 1)
  .map((person) => asSubscriber(person, { isSubscribed: true, priority: true, role: "owner" }));

const mockAllPrioritySubscribers = mockPeople
  .slice(0, 2)
  .map((person, index) =>
    asSubscriber(person, { isSubscribed: true, priority: true, role: index === 0 ? "Champion" : "Reviewer" }),
  );

// SubscribersSelector Stories
type SubscribersSelectorStory = StoryObj<typeof SubscribersSelector>;

export const SubscribersSelectorDefault: SubscribersSelectorStory = {
  render: () => {
    const [subscriptionType, setSubscriptionType] = useState<SubscribersSelector.SubscriptionOption>(
      SubscribersSelector.SubscriptionOption.ALL,
    );
    const [selectedSubscribers, setSelectedSubscribers] = useState<SubscribersSelector.Subscriber[]>([]);

    return (
      <SubscribersSelector
        subscribers={mockSubscribers}
        selectedSubscribers={selectedSubscribers}
        onSelectedSubscribersChange={(subs) => {
          console.log("Selected subscribers changed:", subs);
          setSelectedSubscribers(subs);
        }}
        subscriptionType={subscriptionType}
        onSubscriptionTypeChange={(type) => {
          console.log("Subscription type changed:", type);
          setSubscriptionType(type);
        }}
        alwaysNotify={[]}
        allSubscribersLabel="All 6 people who have access to this resource"
      />
    );
  },
};

export const SubscribersSelectorWithPrioritySubscribers: SubscribersSelectorStory = {
  render: () => {
    const [subscriptionType, setSubscriptionType] = useState<SubscribersSelector.SubscriptionOption>(
      SubscribersSelector.SubscriptionOption.ALL,
    );
    const [selectedSubscribers, setSelectedSubscribers] =
      useState<SubscribersSelector.Subscriber[]>(mockPrioritySubscribers);

    return (
      <SubscribersSelector
        subscribers={mockSubscribers}
        selectedSubscribers={selectedSubscribers}
        onSelectedSubscribersChange={(subs) => {
          console.log("Selected subscribers changed:", subs);
          setSelectedSubscribers(subs);
        }}
        subscriptionType={subscriptionType}
        onSubscriptionTypeChange={(type) => {
          console.log("Subscription type changed:", type);
          setSubscriptionType(type);
        }}
        alwaysNotify={mockPrioritySubscribers}
        allSubscribersLabel="All 6 people contributing to Project Alpha"
      />
    );
  },
};

export const SubscribersSelectorAllPrioritySubscribers: SubscribersSelectorStory = {
  render: () => {
    return (
      <SubscribersSelector
        subscribers={mockAllPrioritySubscribers}
        selectedSubscribers={mockAllPrioritySubscribers}
        onSelectedSubscribersChange={(subs) => {
          console.log("Selected subscribers changed:", subs);
        }}
        subscriptionType={SubscribersSelector.SubscriptionOption.NONE}
        onSubscriptionTypeChange={(type) => {
          console.log("Subscription type changed:", type);
        }}
        alwaysNotify={mockAllPrioritySubscribers}
        allSubscribersLabel="All 2 people contributing to Launch customer referral program"
      />
    );
  },
};

export const SubscribersSelectorSelectedPeople: SubscribersSelectorStory = {
  render: () => {
    const [subscriptionType, setSubscriptionType] = useState<SubscribersSelector.SubscriptionOption>(
      SubscribersSelector.SubscriptionOption.SELECTED,
    );
    const initialSelected = [mockSubscribers[0], mockSubscribers[2], mockSubscribers[4]].filter(
      (s): s is SubscribersSelector.Subscriber => s !== undefined,
    );
    const [selectedSubscribers, setSelectedSubscribers] = useState<SubscribersSelector.Subscriber[]>(initialSelected);

    return (
      <SubscribersSelector
        subscribers={mockSubscribers}
        selectedSubscribers={selectedSubscribers}
        onSelectedSubscribersChange={(subs) => {
          console.log("Selected subscribers changed:", subs);
          setSelectedSubscribers(subs);
        }}
        subscriptionType={subscriptionType}
        onSubscriptionTypeChange={(type) => {
          console.log("Subscription type changed:", type);
          setSubscriptionType(type);
        }}
        alwaysNotify={[]}
        allSubscribersLabel="All 6 people who are members of the Engineering space"
      />
    );
  },
};

export const SubscribersSelectorNone: SubscribersSelectorStory = {
  render: () => {
    const [subscriptionType, setSubscriptionType] = useState<SubscribersSelector.SubscriptionOption>(
      SubscribersSelector.SubscriptionOption.NONE,
    );
    const [selectedSubscribers, setSelectedSubscribers] = useState<SubscribersSelector.Subscriber[]>([]);

    return (
      <SubscribersSelector
        subscribers={mockSubscribers}
        selectedSubscribers={selectedSubscribers}
        onSelectedSubscribersChange={(subs) => {
          console.log("Selected subscribers changed:", subs);
          setSelectedSubscribers(subs);
        }}
        subscriptionType={subscriptionType}
        onSubscriptionTypeChange={(type) => {
          console.log("Subscription type changed:", type);
          setSubscriptionType(type);
        }}
        alwaysNotify={[]}
        allSubscribersLabel="All 6 people who have access"
      />
    );
  },
};

function EditNotificationSelector({ subscribers }: Pick<SubscribersSelector.Props, "subscribers">) {
  const [subscriptionType, setSubscriptionType] = useState<SubscribersSelector.SubscriptionOption>(
    SubscribersSelector.SubscriptionOption.ALL,
  );
  const [selectedSubscribers, setSelectedSubscribers] = useState<SubscribersSelector.Subscriber[]>([]);

  return (
    <SubscribersSelector
      mode="edit"
      subscribers={subscribers}
      selectedSubscribers={selectedSubscribers}
      onSelectedSubscribersChange={setSelectedSubscribers}
      subscriptionType={subscriptionType}
      onSubscriptionTypeChange={setSubscriptionType}
      alwaysNotify={[]}
      allSubscribersLabel="All subscribers"
    />
  );
}

export const SubscribersSelectorEdit: SubscribersSelectorStory = {
  render: () => <EditNotificationSelector subscribers={mockSubscribedPeople} />,
};

export const SubscribersSelectorEditWithoutSubscribers: SubscribersSelectorStory = {
  render: () => <EditNotificationSelector subscribers={[]} />,
};

// CurrentSubscriptions Stories
type CurrentSubscriptionsStory = StoryObj<typeof CurrentSubscriptions>;

export const CurrentSubscriptionsSubscribed: CurrentSubscriptionsStory = {
  render: () => {
    const [subscribedPeople, setSubscribedPeople] = useState<SubscribersSelector.Subscriber[]>(mockSubscribedPeople);
    const [isSubscribed, setIsSubscribed] = useState(true);

    return (
      <CurrentSubscriptions
        subscribers={mockSubscribers}
        subscribedPeople={subscribedPeople}
        isCurrentUserSubscribed={isSubscribed}
        resourceName="document"
        onSubscribe={() => {
          console.log("Subscribe clicked");
          setIsSubscribed(true);
        }}
        onUnsubscribe={() => {
          console.log("Unsubscribe clicked");
          setIsSubscribed(false);
        }}
        onEditSubscribers={(ids) => {
          console.log("Edit subscribers:", ids);
          const updated = mockSubscribers.filter((s) => ids.includes(s.person?.id || ""));
          setSubscribedPeople(updated);
        }}
        canEditSubscribers={true}
      />
    );
  },
};

export const CurrentSubscriptionsNotSubscribed: CurrentSubscriptionsStory = {
  render: () => {
    const [subscribedPeople, setSubscribedPeople] = useState<SubscribersSelector.Subscriber[]>(mockSubscribedPeople);
    const [isSubscribed, setIsSubscribed] = useState(false);

    return (
      <CurrentSubscriptions
        subscribers={mockSubscribers}
        subscribedPeople={subscribedPeople}
        isCurrentUserSubscribed={isSubscribed}
        resourceName="check-in"
        onSubscribe={() => {
          console.log("Subscribe clicked");
          setIsSubscribed(true);
        }}
        onUnsubscribe={() => {
          console.log("Unsubscribe clicked");
          setIsSubscribed(false);
        }}
        onEditSubscribers={(ids) => {
          console.log("Edit subscribers:", ids);
          const updated = mockSubscribers.filter((s) => ids.includes(s.person?.id || ""));
          setSubscribedPeople(updated);
        }}
        canEditSubscribers={true}
      />
    );
  },
};

export const CurrentSubscriptionsNoSubscribers: CurrentSubscriptionsStory = {
  render: () => {
    const [subscribedPeople, setSubscribedPeople] = useState<SubscribersSelector.Subscriber[]>([]);
    const [isSubscribed, setIsSubscribed] = useState(false);

    return (
      <CurrentSubscriptions
        subscribers={mockSubscribers}
        subscribedPeople={subscribedPeople}
        isCurrentUserSubscribed={isSubscribed}
        resourceName="discussion"
        onSubscribe={() => {
          console.log("Subscribe clicked");
          setIsSubscribed(true);
        }}
        onUnsubscribe={() => {
          console.log("Unsubscribe clicked");
          setIsSubscribed(false);
        }}
        onEditSubscribers={(ids) => {
          console.log("Edit subscribers:", ids);
          const updated = mockSubscribers.filter((s) => ids.includes(s.person?.id || ""));
          setSubscribedPeople(updated);
        }}
        canEditSubscribers={true}
      />
    );
  },
};

export const CurrentSubscriptionsLoading: CurrentSubscriptionsStory = {
  render: () => {
    return (
      <CurrentSubscriptions
        subscribers={mockSubscribers}
        subscribedPeople={mockSubscribedPeople}
        isCurrentUserSubscribed={false}
        resourceName="update"
        onSubscribe={() => console.log("Subscribe clicked")}
        onUnsubscribe={() => console.log("Unsubscribe clicked")}
        onEditSubscribers={(ids) => console.log("Edit subscribers:", ids)}
        isSubscribeLoading={true}
        canEditSubscribers={true}
      />
    );
  },
};
