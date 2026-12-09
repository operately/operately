import React from "react";
import { act, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import type { Editor, JSONContent } from "@tiptap/core";

import { FileEditPage } from "../FileEditPage";
import { LinkEditPage } from "../LinkEditPage";
import { Form } from "./Form";
import { RichTextArea } from "./RichTextArea";
import { Submit } from "./Submit";
import { TitleInput } from "./TitleInput";
import { useForm } from "./useForm";
import { emptyContent } from "../RichContent/contentOps";
import { clearLocalDraft, readLocalDraft, writeLocalDraft } from "../RichEditor/localDrafts";
import { createMockRichEditorHandlers } from "../utils/storybook/richEditor";

const url = "http://localhost:4100/operately-0big/projects/launch-customer-referral-EwQh6iWhvcvMDGDo6zt2Yp";
const handlers = createMockRichEditorHandlers();
const submittedContent = {
  type: "doc",
  content: [{ type: "paragraph", content: [{ type: "text", text: "Draft" }] }],
};
const newerContent = {
  type: "doc",
  content: [{ type: "paragraph", content: [{ type: "text", text: "Newer draft" }] }],
};
const originalContent = {
  type: "doc",
  content: [{ type: "paragraph", content: [{ type: "text", text: "Original body" }] }],
};
const urlDraft = {
  type: "doc",
  content: [
    {
      type: "paragraph",
      content: [{ type: "text", text: url, marks: [{ type: "link", attrs: { href: url } }] }],
    },
  ],
};

function replaceEditorContent(container: HTMLElement, content: JSONContent) {
  const element = container.querySelector<HTMLElement & { editor: Editor }>('[contenteditable="true"]');
  if (!element?.editor) throw new Error("Editor did not mount");
  act(() => {
    element.editor.commands.setContent(content, { emitUpdate: true });
  });
}

it.each([
  { outcome: "the save fails", succeeds: false, newerDraft: null, expectedDraft: submittedContent },
  { outcome: "the save succeeds", succeeds: true, newerDraft: null, expectedDraft: null },
  {
    outcome: "the save succeeds and a newer draft exists",
    succeeds: true,
    newerDraft: newerContent,
    expectedDraft: newerContent,
  },
  {
    outcome: "the user reverts to the original body while the save is pending",
    succeeds: true,
    newerDraft: originalContent,
    expectedDraft: originalContent,
  },
])("waits for the save result after unmount when $outcome", async ({ succeeds, newerDraft, expectedDraft }) => {
  const draft = { key: "test:pending-save:body" };
  const initialContent = originalContent;
  const savedContent = { content: submittedContent.content, type: "doc" };
  const request = Promise.withResolvers<boolean>();
  const submit = jest.fn(() => request.promise);

  function DraftForm() {
    const form = useForm({ fields: { body: initialContent }, submit });

    return (
      <Form form={form}>
        <RichTextArea field="body" richTextHandlers={handlers} localDraftKey={draft.key} rebaseLocalDraftOnSave />
        <Submit />
      </Form>
    );
  }

  writeLocalDraft(draft, submittedContent, initialContent);
  try {
    const { container, unmount } = render(
      <MemoryRouter>
        <DraftForm />
      </MemoryRouter>,
    );
    fireEvent.click(screen.getByRole("button", { name: "Save" }));
    expect(submit).toHaveBeenCalledTimes(1);
    if (newerDraft) replaceEditorContent(container, newerDraft);
    unmount();
    await act(async () => request.resolve(succeeds));

    expect(readLocalDraft(draft, succeeds ? savedContent : initialContent)).toEqual(expectedDraft);
    if (succeeds) expect(readLocalDraft(draft, initialContent)).toBeNull();
  } finally {
    clearLocalDraft(draft);
  }
});

it.each([
  { resource: "file", Page: FileEditPage },
  { resource: "link", Page: LinkEditPage },
])("recovers a later edit to a saved $resource description", async ({ resource, Page }) => {
  const draft = { key: `form:${window.location.pathname}:description` };
  const request = Promise.withResolvers<boolean>();
  const onSubmit = jest.fn(() => request.promise);

  writeLocalDraft(draft, submittedContent, originalContent);
  try {
    const { container, unmount } = render(
      <MemoryRouter>
        <Page
          pageTitle="Edit resource"
          navigation={[]}
          richTextHandlers={handlers}
          initialTitle="Reference.txt"
          {...(resource === "link" && { initialUrl: "https://example.com" })}
          initialDescription={originalContent}
          cancelLink="/resource"
          onSubmit={onSubmit}
        />
      </MemoryRouter>,
    );
    fireEvent.click(screen.getByRole("button", { name: "Save" }));
    expect(onSubmit).toHaveBeenCalledTimes(1);
    replaceEditorContent(container, newerContent);
    unmount();
    await act(async () => request.resolve(true));

    expect(readLocalDraft(draft, submittedContent)).toEqual(newerContent);
  } finally {
    clearLocalDraft(draft);
  }
});

it.each([
  { outcome: "a later edit after a successful save", content: submittedContent, laterEdit: newerContent },
  { outcome: "a restored URL submitted without changes", content: urlDraft, laterEdit: null },
])("recovers the right draft for $outcome", async ({ content, laterEdit }) => {
  const draft = { key: "test:confirmed-save:body" };
  const request = Promise.withResolvers<boolean>();
  const submit = jest.fn(() => request.promise);

  function DraftForm() {
    const form = useForm({ fields: { body: emptyContent() }, submit });

    return (
      <Form form={form}>
        <RichTextArea field="body" richTextHandlers={handlers} localDraftKey={draft.key} rebaseLocalDraftOnSave />
        <Submit />
      </Form>
    );
  }

  writeLocalDraft(draft, content, emptyContent());
  try {
    const { container } = render(
      <MemoryRouter>
        <DraftForm />
      </MemoryRouter>,
    );
    fireEvent.click(screen.getByRole("button", { name: "Save" }));
    expect(submit).toHaveBeenCalledTimes(1);
    await act(async () => request.resolve(true));
    if (laterEdit) {
      replaceEditorContent(container, laterEdit);
      expect(readLocalDraft(draft, submittedContent)).toEqual(laterEdit);
    }
    expect(readLocalDraft(draft, emptyContent())).toBeNull();
  } finally {
    clearLocalDraft(draft);
  }
});

it("keeps a pasted project link when immediately submitting a new discussion", async () => {
  const submit = jest.fn();

  function DiscussionForm() {
    const form = useForm({ fields: { title: "", body: emptyContent() }, submit: async () => submit(form.values) });

    return (
      <Form form={form}>
        <TitleInput field="title" testId="discussion-title" />
        <RichTextArea field="body" richTextHandlers={handlers} localDraftKey={null} />
        <Submit saveText="Post" />
      </Form>
    );
  }

  const { container } = render(
    <MemoryRouter>
      <DiscussionForm />
    </MemoryRouter>,
  );
  const editable = container.querySelector('[contenteditable="true"]');
  if (!editable) throw new Error("Editor did not mount");

  fireEvent.change(screen.getByRole("textbox"), { target: { value: "Project link" } });
  fireEvent.paste(editable, {
    clipboardData: {
      getData: (type: string) => (type === "text/plain" ? url : ""),
      items: [],
      files: [],
    },
  });
  expect(editable.querySelector("a")?.getAttribute("href")).toBe(url);
  fireEvent.click(screen.getByRole("button", { name: "Post" }));

  await waitFor(() => expect(submit).toHaveBeenCalledTimes(1));
  expect(submit.mock.calls[0][0].body.content[0].content).toMatchObject([
    { text: url, marks: [{ type: "link", attrs: { href: url } }] },
  ]);
});
