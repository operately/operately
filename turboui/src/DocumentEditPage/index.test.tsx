import React from "react";
import { act, fireEvent, render, screen } from "@testing-library/react";
import "@testing-library/jest-dom";
import { MemoryRouter } from "react-router";

import { DocumentEditPage } from "./index";
import { SubscribersSelector } from "../Subscriptions";
import { emptyContent } from "../RichContent/contentOps";
import { clearLocalDraft, writeLocalDraft } from "../RichEditor/localDrafts";
import { createMockRichEditorHandlers } from "../utils/storybook/richEditor";
import { asSubscriber, genPeople } from "../utils/storybook/genPeople";

const mockPeople = genPeople(3);

const mockSubscribers: SubscribersSelector.Subscriber[] = mockPeople.map((person) => asSubscriber(person));

const navigation = [
  { to: "/spaces/space-1", label: "Product" },
  { to: "/resource-hubs/hub-1", label: "Documents & Files" },
  { to: "/documents/doc-1", label: "Launch Checklist" },
];

function subscriptionsProps(): SubscribersSelector.Props {
  return {
    subscribers: mockSubscribers,
    selectedSubscribers: [],
    onSelectedSubscribersChange: jest.fn(),
    subscriptionType: SubscribersSelector.SubscriptionOption.ALL,
    onSubscriptionTypeChange: jest.fn(),
    alwaysNotify: [],
    allSubscribersLabel: "Everyone who has access to Documents & Files",
  };
}

describe("DocumentEditPage", () => {
  test("restores the unsaved body after a failed save", async () => {
    const savedContent = {
      type: "doc",
      content: [{ type: "paragraph", content: [{ type: "text", text: "Saved launch checklist" }] }],
    };
    const unsavedContent = {
      type: "doc",
      content: [{ type: "paragraph", content: [{ type: "text", text: "Unsaved launch notes" }] }],
    };
    const draft = { key: `form:${window.location.pathname}:content` };
    const onSubmit = jest.fn().mockResolvedValue(false);
    const page = (
      <MemoryRouter>
        <DocumentEditPage
          pageTitle="Edit Document"
          navigation={navigation}
          richTextHandlers={createMockRichEditorHandlers()}
          initialTitle="Launch Checklist"
          initialContent={savedContent}
          cancelLink="/documents/doc-1"
          hideSubscriptions
          hidePublishAction
          onSubmit={onSubmit}
        />
      </MemoryRouter>
    );

    writeLocalDraft(draft, unsavedContent, savedContent);
    try {
      const { unmount } = render(page);
      await act(async () => {
        fireEvent.click(screen.getByRole("button", { name: "Save Changes" }));
      });
      expect(onSubmit).toHaveBeenCalledTimes(1);

      unmount();
      render(page);
      expect(screen.getByText("Unsaved launch notes")).toBeInTheDocument();
    } finally {
      clearLocalDraft(draft);
    }
  });

  test("shows subscriptions, publish action, and save/cancel for drafts", () => {
    render(
      <MemoryRouter>
        <DocumentEditPage
          pageTitle="Edit Document"
          navigation={navigation}
          testId="resource-hub-edit-document-page"
          richTextHandlers={createMockRichEditorHandlers()}
          initialTitle="Launch Checklist"
          initialContent={emptyContent()}
          cancelLink="/documents/doc-1"
          subscriptions={subscriptionsProps()}
          onSubmit={jest.fn().mockResolvedValue(true)}
        />
      </MemoryRouter>,
    );

    expect(document.querySelector('[data-test-id="resource-hub-edit-document-page"]')).toBeInTheDocument();
    expect(screen.getByText("When I post this, notify:")).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Save Changes" })).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Publish Now" })).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Cancel" })).toBeInTheDocument();
  });

  test("hides subscriptions and publish action when hide flags are set", () => {
    render(
      <MemoryRouter>
        <DocumentEditPage
          pageTitle={["Edit Document", "Launch Playbook"]}
          navigation={[
            { to: "/spaces/space-1", label: "Product" },
            { to: "/project-templates/template-1", label: "Launch Playbook" },
          ]}
          testId="project-template-edit-document-page"
          richTextHandlers={createMockRichEditorHandlers()}
          initialTitle="Launch Checklist"
          initialContent={emptyContent()}
          cancelLink="/project-templates/template-1/documents/node-1"
          hideSubscriptions
          hidePublishAction
          onSubmit={jest.fn().mockResolvedValue(true)}
        />
      </MemoryRouter>,
    );

    expect(document.querySelector('[data-test-id="project-template-edit-document-page"]')).toBeInTheDocument();
    expect(screen.queryByText("When I post this, notify:")).not.toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Save Changes" })).toBeInTheDocument();
    expect(screen.queryByRole("button", { name: "Publish Now" })).not.toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Cancel" })).toBeInTheDocument();
  });
});
