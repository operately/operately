import {
  clearLocalDraft,
  hasLocalDraft,
  isRichTextEmpty,
  prepareLocalDraftSave,
  readLocalDraft,
  writeLocalDraft,
} from "./localDrafts";

const emptyDoc = { type: "doc", content: [{ type: "paragraph" }] };
const baseDoc = { type: "doc", content: [{ type: "paragraph", content: [{ type: "text", text: "Original" }] }] };
const draftDoc = { type: "doc", content: [{ type: "paragraph", content: [{ type: "text", text: "Draft" }] }] };

describe("local rich text drafts", () => {
  beforeEach(() => {
    window.localStorage.clear();
    jest.spyOn(Date, "now").mockReturnValue(1_000);
  });

  afterEach(() => {
    jest.restoreAllMocks();
  });

  it("keeps drafts valid across automatic title changes and stores only source", () => {
    const href = "/acme/projects/example";
    const doc = (title: string) => ({
      type: "doc",
      content: [
        {
          type: "paragraph",
          content: [
            {
              type: "text",
              text: title,
              marks: [
                { type: "link", attrs: { href, operatelyResourceLink: { originalText: href, resolvedText: title } } },
              ],
            },
          ],
        },
      ],
    });
    writeLocalDraft({ key: "link-draft" }, draftDoc, doc("Before"));
    expect(readLocalDraft({ key: "link-draft" }, doc("After"))).toEqual(draftDoc);
    expect(localStorage.getItem("operately:rich-text-draft:link-draft")).not.toContain("operatelyResourceLink");
  });

  it("preserves custom link labels in saved drafts", () => {
    const resolved = {
      type: "doc",
      content: [
        {
          type: "paragraph",
          content: [
            {
              type: "text",
              text: "Website",
              marks: [{ type: "link", attrs: { href: "/acme/projects/website" } }],
            },
          ],
        },
      ],
    };
    writeLocalDraft({ key: "resolved-link" }, resolved, emptyDoc);
    expect(readLocalDraft({ key: "resolved-link" }, emptyDoc)).toEqual(resolved);
  });

  it("restores a draft when it was based on the current content", () => {
    writeLocalDraft({ key: "task:1:description" }, draftDoc, baseDoc);

    expect(readLocalDraft({ key: "task:1:description" }, baseDoc)).toEqual(draftDoc);
  });

  it("restores a draft for editors that started without content", () => {
    writeLocalDraft({ key: "discussion:1:new-comment" }, draftDoc, undefined);

    expect(readLocalDraft({ key: "discussion:1:new-comment" }, undefined)).toEqual(draftDoc);
    expect(hasLocalDraft({ key: "discussion:1:new-comment" }, undefined)).toBe(true);
  });

  it("does not restore a draft when the base content changed", () => {
    writeLocalDraft({ key: "task:1:description" }, draftDoc, baseDoc);

    const changedBase = { type: "doc", content: [{ type: "paragraph", content: [{ type: "text", text: "Changed" }] }] };

    expect(readLocalDraft({ key: "task:1:description" }, changedBase)).toBeNull();
  });

  it("leaves a draft based on another saved version alone", () => {
    const options = { key: "document:1:content", rebaseOnSave: true };
    const differentBase = { type: "doc", content: [{ type: "paragraph", content: [{ type: "text", text: "Other" }] }] };
    const differentDraft = {
      type: "doc",
      content: [{ type: "paragraph", content: [{ type: "text", text: "Other draft" }] }],
    };
    writeLocalDraft(options, draftDoc, baseDoc);
    const confirmSave = prepareLocalDraftSave(options, draftDoc);
    if (!confirmSave) throw new Error("The submitted draft was not found");

    writeLocalDraft(options, differentDraft, differentBase);
    confirmSave();

    expect(readLocalDraft(options, differentBase)).toEqual(differentDraft);
  });

  it("removes drafts that match the base content or are empty", () => {
    writeLocalDraft({ key: "task:1:description" }, draftDoc, baseDoc);
    writeLocalDraft({ key: "task:1:description" }, baseDoc, baseDoc);

    expect(readLocalDraft({ key: "task:1:description" }, baseDoc)).toBeNull();

    writeLocalDraft({ key: "task:1:description" }, draftDoc, baseDoc);
    writeLocalDraft({ key: "task:1:description" }, emptyDoc, baseDoc);

    expect(readLocalDraft({ key: "task:1:description" }, baseDoc)).toBeNull();
  });

  it("expires old drafts", () => {
    writeLocalDraft({ key: "task:1:description" }, draftDoc, baseDoc);

    jest.spyOn(Date, "now").mockReturnValue(3_000);

    expect(readLocalDraft({ key: "task:1:description", ttlMs: 1_000 }, baseDoc)).toBeNull();
  });

  it("clears a draft explicitly", () => {
    writeLocalDraft({ key: "task:1:description" }, draftDoc, baseDoc);
    clearLocalDraft({ key: "task:1:description" });

    expect(readLocalDraft({ key: "task:1:description" }, baseDoc)).toBeNull();
  });

  it("treats blank rich text documents as empty", () => {
    expect(isRichTextEmpty(emptyDoc)).toBe(true);
    expect(isRichTextEmpty(draftDoc)).toBe(false);
  });
});
