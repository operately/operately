import { useTranslation } from "react-i18next";
import React, { useState, useEffect } from "react";
import type { Subscriber as ApiSubscriber } from "../ApiTypes";
import { Avatar } from "../Avatar";
import { RadioGroup, Radio } from "./components/RadioGroup";
import { SubscribersSelectorModal } from "./components/SubscribersSelectorModal";
import { sortSubscribersByName } from "./utils";

export function SubscribersSelector({
  subscribers,
  selectedSubscribers,
  onSelectedSubscribersChange,
  subscriptionType,
  onSubscriptionTypeChange,
  alwaysNotify,
  allSubscribersLabel,
  testIdPrefix = "subscribe",
  mode = "post",
}: SubscribersSelector.Props) {
  const { t } = useTranslation();
  const [showModal, setShowModal] = useState(false);

  // Automatically open modal when switching to SELECTED option
  useEffect(() => {
    if (mode === "post" && subscriptionType === SubscribersSelector.SubscriptionOption.SELECTED) {
      setShowModal(true);
    }
  }, [mode, subscriptionType]);

  const hasSubscribers = subscribers.length > 0;
  if (!hasSubscribers && mode === "post") return null;

  const heading = mode === "edit" ? t("Who should be notified about this edit?") : t("When I post this, notify:");

  if (hasSubscribers && alwaysNotify.length >= subscribers.length) {
    return <AlwaysNotifyOnly heading={heading} subscribers={subscribers} allSubscribersLabel={allSubscribersLabel} />;
  }

  function handleTypeChange(type: string) {
    const option = type as SubscribersSelector.SubscriptionOption;
    if (mode === "edit" && option === SubscribersSelector.SubscriptionOption.SELECTED) {
      setShowModal(true);
      return;
    }

    onSubscriptionTypeChange(option);
  }

  function handleSaveSelection(selected: SubscribersSelector.Subscriber[]) {
    onSelectedSubscribersChange(selected);
    if (mode === "edit") {
      onSubscriptionTypeChange(
        selected.length > 0
          ? SubscribersSelector.SubscriptionOption.SELECTED
          : SubscribersSelector.SubscriptionOption.NONE,
      );
    }
  }

  return (
    <div>
      <p className="font-bold mb-1.5">{heading}</p>

      <RadioGroup name="subscriptions-options" onChange={handleTypeChange} value={subscriptionType}>
        <SubscriptionOptionItem
          label={allSubscribersLabel}
          value={SubscribersSelector.SubscriptionOption.ALL}
          subscribers={subscribers}
          isSelected={subscriptionType === SubscribersSelector.SubscriptionOption.ALL}
          testId={`${testIdPrefix}-all`}
        />

        <div onClick={hasSubscribers ? () => setShowModal(true) : undefined}>
          <SubscriptionOptionItem
            label={t("Only the people I select")}
            value={SubscribersSelector.SubscriptionOption.SELECTED}
            subscribers={selectedSubscribers}
            isSelected={subscriptionType === SubscribersSelector.SubscriptionOption.SELECTED}
            disabled={!hasSubscribers}
            testId={`${testIdPrefix}-specific-people`}
          />
        </div>

        <SubscriptionOptionItem
          label={t("No one")}
          value={SubscribersSelector.SubscriptionOption.NONE}
          subscribers={[]}
          isSelected={subscriptionType === SubscribersSelector.SubscriptionOption.NONE}
          testId={`${testIdPrefix}-no-one`}
        />
      </RadioGroup>

      <SubscribersSelectorModal
        isOpen={showModal}
        onClose={() => setShowModal(false)}
        subscribers={subscribers}
        selectedSubscribers={selectedSubscribers}
        alwaysNotify={alwaysNotify}
        onSave={handleSaveSelection}
      />
    </div>
  );
}

function AlwaysNotifyOnly({
  heading,
  subscribers,
  allSubscribersLabel,
}: {
  heading: string;
  subscribers: SubscribersSelector.Subscriber[];
  allSubscribersLabel: string;
}) {
  return (
    <div>
      <p className="font-bold mb-1.5">{heading}</p>
      <div className="my-1">
        <p className="text-content-accent">{allSubscribersLabel}</p>
        <SelectedPeople subscribers={subscribers} hide={false} indent={false} />
      </div>
    </div>
  );
}

interface SubscriptionOptionItemProps {
  label: string;
  value: SubscribersSelector.SubscriptionOption;
  subscribers: SubscribersSelector.Subscriber[];
  isSelected: boolean;
  disabled?: boolean;
  testId: string;
}

function SubscriptionOptionItem({
  label,
  value,
  subscribers,
  isSelected,
  disabled,
  testId,
}: SubscriptionOptionItemProps) {
  return (
    <div className="my-1">
      <Radio label={label} value={value} testId={testId} disabled={disabled} />
      <SelectedPeople subscribers={subscribers} hide={!isSelected} />
    </div>
  );
}

function SelectedPeople({
  subscribers,
  hide,
  indent = true,
}: {
  subscribers: SubscribersSelector.Subscriber[];
  hide: boolean;
  indent?: boolean;
}) {
  if (subscribers.length === 0 || hide) return null;

  const sortedSubscribers = sortSubscribersByName(subscribers);

  return (
    <div className={["flex flex-wrap gap-2", indent ? "ml-6" : ""].join(" ")}>
      {sortedSubscribers.map((subscriber) => {
        if (!subscriber.person) return null;
        return <Avatar person={subscriber.person} size="tiny" key={subscriber.person.id} />;
      })}
    </div>
  );
}

export namespace SubscribersSelector {
  export type Subscriber = ApiSubscriber;

  export enum SubscriptionOption {
    ALL = "all",
    SELECTED = "selected",
    NONE = "none",
  }

  export interface Props {
    subscribers: Subscriber[];
    selectedSubscribers: Subscriber[];
    onSelectedSubscribersChange: (subscribers: Subscriber[]) => void;
    subscriptionType: SubscriptionOption;
    onSubscriptionTypeChange: (type: SubscriptionOption) => void;
    alwaysNotify: Subscriber[];
    allSubscribersLabel: string;
    testIdPrefix?: string;
    mode?: "post" | "edit";
  }
}
