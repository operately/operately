import React from "react";
import { act, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { MemoryRouter } from "react-router";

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

it.each([
  { outcome: "the save fails", succeeds: false, newerDraft: null, expectedDraft: submittedContent },
  { outcome: "the save succeeds", succeeds: true, newerDraft: null, expectedDraft: null },
  {
    outcome: "the save succeeds and a newer draft exists",
    succeeds: true,
    newerDraft: newerContent,
    expectedDraft: newerContent,
  },
])("waits for the save result after unmount when $outcome", async ({ succeeds, newerDraft, expectedDraft }) => {
  const draft = { key: "test:pending-save:body" };
  const initialContent = emptyContent();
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
    const { unmount } = render(
      <MemoryRouter>
        <DraftForm />
      </MemoryRouter>,
    );
    fireEvent.click(screen.getByRole("button", { name: "Save" }));
    expect(submit).toHaveBeenCalledTimes(1);
    if (newerDraft) writeLocalDraft(draft, newerDraft, initialContent);
    unmount();
    expect(readLocalDraft(draft, initialContent)).toEqual(newerDraft ?? submittedContent);
    await act(async () => request.resolve(succeeds));

    expect(readLocalDraft(draft, succeeds ? savedContent : initialContent)).toEqual(expectedDraft);
    if (succeeds) expect(readLocalDraft(draft, initialContent)).toBeNull();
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
