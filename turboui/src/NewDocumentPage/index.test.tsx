import React from "react";
import { act, fireEvent, render, screen } from "@testing-library/react";
import "@testing-library/jest-dom";
import { MemoryRouter } from "react-router";

import { NewDocumentPage } from "./index";
import { SubscribersSelector } from "../Subscriptions";
import { emptyContent } from "../RichContent/contentOps";
import { clearLocalDraft, writeLocalDraft } from "../RichEditor/localDrafts";
import { createMockRichEditorHandlers } from "../utils/storybook/richEditor";
import { asSubscriber, genPeople } from "../utils/storybook/genPeople";
import { i18n, setupTestCatalog } from "../../test/i18n";

setupTestCatalog();

const mockPeople = genPeople(3);

const mockSubscribers: SubscribersSelector.Subscriber[] = mockPeople.map((person) => asSubscriber(person));

const navigation = [
  { to: "/spaces/space-1", label: "Product" },
  { to: "/resource-hubs/hub-1", label: "Documents & Files" },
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

describe("NewDocumentPage", () => {
  test.each([
    { outcome: "creation fails", succeeds: false, laterText: null },
    { outcome: "creation succeeds with later edits", succeeds: true, laterText: "Launch notes with later edits" },
  ])("restores the unsaved body when $outcome", async ({ succeeds, laterText }) => {
    const unsavedContent = {
      type: "doc",
      content: [{ type: "paragraph", content: [{ type: "text", text: "Unsaved launch notes" }] }],
    };
    const draft = { key: `form:${window.location.pathname}:content` };
    const request = Promise.withResolvers<boolean>();
    const onSubmit = jest.fn(() => request.promise);
    const page = (
      <MemoryRouter>
        <NewDocumentPage
          pageTitle="New Document"
          navigation={navigation}
          richTextHandlers={createMockRichEditorHandlers()}
          cancelLink="/resource-hubs/hub-1"
          hideSubscriptions
          onSubmit={onSubmit}
        />
      </MemoryRouter>
    );

    writeLocalDraft(draft, unsavedContent, emptyContent());
    try {
      const { container, unmount } = render(page);
      fireEvent.change(screen.getByRole("textbox"), { target: { value: "Launch Checklist" } });
      fireEvent.click(screen.getByRole("button", { name: "Save as draft" }));
      expect(onSubmit).toHaveBeenCalledTimes(1);
      if (laterText) {
        const editor = container.querySelector('[contenteditable="true"]');
        if (!editor) throw new Error("Editor did not mount");
        fireEvent.paste(editor, {
          clipboardData: { getData: (type: string) => (type === "text/plain" ? laterText : ""), items: [], files: [] },
        });
      }

      unmount();
      await act(async () => request.resolve(succeeds));
      render(page);
      expect(screen.getByText(laterText ?? "Unsaved launch notes", { exact: false })).toBeInTheDocument();
    } finally {
      clearLocalDraft(draft);
    }
  });

  test("shows subscriptions, draft action, and discard link", () => {
    render(
      <MemoryRouter>
        <NewDocumentPage
          pageTitle="New Document"
          navigation={navigation}
          testId="resource-hub-new-document-page"
          richTextHandlers={createMockRichEditorHandlers()}
          cancelLink="/resource-hubs/hub-1"
          subscriptions={subscriptionsProps()}
          onSubmit={jest.fn().mockResolvedValue(true)}
        />
      </MemoryRouter>,
    );

    expect(document.querySelector('[data-test-id="resource-hub-new-document-page"]')).toBeInTheDocument();
    expect(screen.getByText("When I post this, notify:")).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Create document" })).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Save as draft" })).toBeInTheDocument();
    expect(screen.getByRole("link", { name: "Discard this document" })).toHaveAttribute("href", "/resource-hubs/hub-1");
  });

  test("hides subscriptions and draft action when hide flags are set", () => {
    render(
      <MemoryRouter>
        <NewDocumentPage
          pageTitle={["New Document", "Launch Playbook"]}
          navigation={[
            { to: "/spaces/space-1", label: "Product" },
            { to: "/project-templates/template-1", label: "Launch Playbook" },
          ]}
          testId="project-template-new-document-page"
          richTextHandlers={createMockRichEditorHandlers()}
          cancelLink="/project-templates/template-1?tab=docs-and-files"
          hideSubscriptions
          hideDraftActions
          onSubmit={jest.fn().mockResolvedValue(true)}
        />
      </MemoryRouter>,
    );

    expect(document.querySelector('[data-test-id="project-template-new-document-page"]')).toBeInTheDocument();
    expect(screen.queryByText("When I post this, notify:")).not.toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Create document" })).toBeInTheDocument();
    expect(screen.queryByRole("button", { name: "Save as draft" })).not.toBeInTheDocument();
    expect(screen.getByRole("link", { name: "Discard this document" })).toHaveAttribute(
      "href",
      "/project-templates/template-1?tab=docs-and-files",
    );
  });

  test("uses substituted catalog copy for the draft action", () => {
    i18n.addResourceBundle("en", "translation", { "Save as draft": "Translated save as draft" }, true, true);

    render(
      <MemoryRouter>
        <NewDocumentPage
          pageTitle="New Document"
          navigation={navigation}
          richTextHandlers={createMockRichEditorHandlers()}
          cancelLink="/resource-hubs/hub-1"
          subscriptions={subscriptionsProps()}
          onSubmit={jest.fn().mockResolvedValue(true)}
        />
      </MemoryRouter>,
    );

    expect(screen.getByRole("button", { name: "Translated save as draft" })).toBeInTheDocument();
  });
});
