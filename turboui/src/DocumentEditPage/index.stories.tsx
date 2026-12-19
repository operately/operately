import type { Meta, StoryObj } from "@storybook/react-vite";
import React, { useState } from "react";
import { userEvent, within } from "storybook/test";
import type { DocumentRecovery } from "./RecoverySession";

import { DocumentEditPage } from "./index";
import { defaultFormattedTimePreferences } from "../FormattedTime";
import type { DocumentEditPage as DocumentEditPageTypes } from "./types";
import { SubscribersSelector } from "../Subscriptions";
import { emptyContent } from "../RichContent/contentOps";
import { createMockRichEditorHandlers } from "../utils/storybook/richEditor";
import { asSubscriber, genPeople } from "../utils/storybook/genPeople";
import { richTextTypographyContent } from "../demos/richTextTypography";

const meta = {
  title: "Pages/DocumentEditPage",
  component: DocumentEditPage,
  parameters: {
    layout: "fullscreen",
    reactRouter: {
      path: "/documents/doc-1/edit",
      routePath: "/documents/:id/edit",
    },
  },
} satisfies Meta<typeof DocumentEditPage>;

export default meta;
type Story = StoryObj<typeof meta>;

const mockPeople = genPeople(6);

const mockSubscribers: SubscribersSelector.Subscriber[] = mockPeople.map((person) =>
  asSubscriber(person, { isSubscribed: false }),
);

const navigation = [
  { to: "/spaces/space-1", label: "Product" },
  { to: "/resource-hubs/hub-1", label: "Documents & Files" },
  { to: "/documents/doc-1", label: "Launch Checklist" },
];

const initialContent = {
  type: "doc",
  content: [
    {
      type: "paragraph",
      content: [{ type: "text", text: "Review the launch checklist before go-live." }],
    },
  ],
};

function useInteractiveSubscriptions(): SubscribersSelector.Props {
  const [subscriptionType, setSubscriptionType] = useState<SubscribersSelector.SubscriptionOption>(
    SubscribersSelector.SubscriptionOption.ALL,
  );
  const [selectedSubscribers, setSelectedSubscribers] = useState<SubscribersSelector.Subscriber[]>([]);

  return {
    subscribers: mockSubscribers,
    selectedSubscribers,
    onSelectedSubscribersChange: setSelectedSubscribers,
    subscriptionType,
    onSubscriptionTypeChange: setSubscriptionType,
    alwaysNotify: [],
    allSubscribersLabel: "Everyone who has access to Documents & Files",
  };
}

export const Default: Story = {
  args: {} as DocumentEditPageTypes.Props,
  render: () => {
    const subscriptions = useInteractiveSubscriptions();

    return (
      <DocumentEditPage
        pageTitle="Edit Document"
        navigation={navigation}
        testId="resource-hub-edit-document-page"
        richTextHandlers={createMockRichEditorHandlers()}
        recovery={{
          key: "storybook:launch",
          base: "1",
          snapshot: null,
          revision: null,
          updatedAt: null,
          formattedTimePreferences: defaultFormattedTimePreferences,
          save: async () => ({ revision: "example" }),
        }}
        initialTitle="Launch Checklist"
        initialContent={initialContent}
        cancelLink="/documents/doc-1"
        subscriptions={subscriptions}
        onSubmit={async (values, meta) => {
          console.log("Submit", values, meta);
          return true;
        }}
      />
    );
  },
};

function recoveryStory(overrides: Partial<DocumentRecovery>, edit = false): Story {
  return {
    args: {} as DocumentEditPageTypes.Props,
    render: () => {
      // Keep story sessions isolated without changing the viewer's browser storage.
      const [storage] = useState(() => new Map<string, string>());
      return (
        <DocumentEditPage
          pageTitle="Edit Document"
          navigation={navigation}
          richTextHandlers={createMockRichEditorHandlers()}
          initialTitle="Launch Checklist"
          initialContent={initialContent}
          recovery={{
            key: "storybook:recovery",
            base: "2",
            snapshot: null,
            revision: null,
            updatedAt: null,
            formattedTimePreferences: defaultFormattedTimePreferences,
            save: async () => ({ revision: "saved" }),
            storage: {
              getItem: (key) => storage.get(key) ?? null,
              setItem: (key, value) => storage.set(key, value),
              removeItem: (key) => storage.delete(key),
            },
            ...overrides,
          }}
          cancelLink="/documents/doc-1"
          hideSubscriptions
          hidePublishAction
          onSubmit={async () => true}
        />
      );
    },
    play: edit
      ? async ({ canvasElement }) => {
          await userEvent.type(within(canvasElement).getByDisplayValue("Launch Checklist"), " v2");
        }
      : undefined,
  };
}

function privateCopy(base: string) {
  return {
    revision: "saved",
    updatedAt: new Date(Date.now() - 3 * 86400000).toISOString(),
    snapshot: JSON.stringify({ base, title: "Launch checklist with edits", content: initialContent }),
  };
}

export const UnsavedEdits = recoveryStory(privateCopy("2"));
export const RestoreOrDiscard = recoveryStory(privateCopy("1"));
export const AutosaveConflict = recoveryStory(
  { save: async (_, revision) => (revision ? { revision: "updated" } : { conflict: privateCopy("2") }) },
  true,
);
export const Saving = recoveryStory({ save: () => new Promise(() => {}) }, true);
export const BrowserOnly = recoveryStory({ readFailed: true }, true);
export const AutosaveUnavailable = recoveryStory(
  {
    readFailed: true,
    storage: {
      getItem: () => null,
      setItem: () => {
        throw new Error("Storage unavailable");
      },
      removeItem: () => {},
    },
  },
  true,
);

export const Published: Story = {
  args: {} as DocumentEditPageTypes.Props,
  render: () => (
    <DocumentEditPage
      pageTitle="Edit Document"
      navigation={navigation}
      testId="resource-hub-edit-document-page"
      richTextHandlers={createMockRichEditorHandlers()}
      initialTitle="Launch Checklist"
      initialContent={initialContent}
      cancelLink="/documents/doc-1"
      hideSubscriptions
      hidePublishAction
      onSubmit={async (values, meta) => {
        console.log("Submit", values, meta);
        return true;
      }}
    />
  ),
};

export const Typography: Story = {
  args: {} as DocumentEditPageTypes.Props,
  render: () => (
    <DocumentEditPage
      pageTitle="Edit Document"
      navigation={navigation}
      richTextHandlers={createMockRichEditorHandlers()}
      initialTitle="Launch plan"
      initialContent={richTextTypographyContent}
      cancelLink="/documents/doc-1"
      hideSubscriptions
      hidePublishAction
      onSubmit={async () => true}
    />
  ),
};

export const Template: Story = {
  args: {} as DocumentEditPageTypes.Props,
  parameters: {
    reactRouter: {
      path: "/project-templates/template-1/documents/node-1/edit",
      routePath: "/project-templates/:templateId/documents/:id/edit",
    },
  },
  render: () => (
    <DocumentEditPage
      pageTitle={["Edit Document", "Launch Playbook"]}
      navigation={[
        { to: "/spaces/space-1", label: "Product" },
        { to: "/spaces/space-1/project-templates", label: "Project Templates" },
        { to: "/project-templates/template-1", label: "Launch Playbook" },
        { to: "/project-templates/template-1?tab=docs-and-files", label: "Docs & Files" },
        { to: "/project-templates/template-1/documents/node-1", label: "Launch Checklist" },
      ]}
      testId="project-template-edit-document-page"
      richTextHandlers={createMockRichEditorHandlers()}
      initialTitle="Launch Checklist"
      initialContent={emptyContent()}
      cancelLink="/project-templates/template-1/documents/node-1"
      hideSubscriptions
      hidePublishAction
      onSubmit={async (values, meta) => {
        console.log("Submit", values, meta);
        return true;
      }}
    />
  ),
};
