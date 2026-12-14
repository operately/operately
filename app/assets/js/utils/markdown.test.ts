import tableFixtures from "../../../test/fixtures/rich_text/tables.json";
import { exportToMarkdown } from "./markdown";

it.each([
  {
    node: { type: "mention", attrs: { label: "Alice" } },
    before: "Thanks ",
    after: "!",
    expected: "Update\n\nThanks @Alice!",
  },
  {
    node: { type: "hardBreak" },
    before: "First line",
    after: "Second line",
    expected: "Update\n\nFirst line  \nSecond line",
  },
  {
    node: { type: "blob", attrs: { filetype: "application/pdf", alt: "Notes", src: "/notes.pdf" } },
    before: "See ",
    after: ".",
    expected: "Update\n\nSee [Notes](/notes.pdf).",
  },
])("preserves paragraph breaks when a $node.type follows text", ({ node, before, after, expected }) => {
  const result = exportToMarkdown({
    type: "doc",
    content: [
      { type: "paragraph", content: [{ type: "text", text: "Update" }] },
      { type: "paragraph", content: [{ type: "text", text: before }, node, { type: "text", text: after }] },
    ],
  });

  expect(result).toBe(expected);
});

it("exports task states, nesting, links, mentions and attachments", () => {
  const result = exportToMarkdown({
    type: "doc",
    content: [
      {
        type: "taskList",
        content: [
          {
            type: "taskItem",
            attrs: { checked: true },
            content: [
              { type: "paragraph", content: [{ type: "text", text: "Done", marks: [{ type: "bold" }] }] },
              {
                type: "taskList",
                content: [
                  {
                    type: "taskItem",
                    attrs: { checked: false },
                    content: [
                      {
                        type: "paragraph",
                        content: [
                          { type: "mention", attrs: { label: "Alice" } },
                          {
                            type: "text",
                            text: " review ",
                            marks: [{ type: "link", attrs: { href: "https://example.com" } }],
                          },
                          {
                            type: "blob",
                            attrs: { filetype: "application/pdf", alt: "Notes", src: "https://example.com/file.pdf" },
                          },
                        ],
                      },
                    ],
                  },
                ],
              },
            ],
          },
        ],
      },
    ],
  });
  expect(result).toContain("- [x] **Done**");
  expect(result).toMatch(/\n\s+- \[ \]/);
  expect(result).toContain("@Alice");
  expect(result).toContain("https://example.com");
  expect(result).toContain("[Notes](https://example.com/file.pdf)");
});

it.each(tableFixtures)("exports tables: $name", ({ document, markdown }) => {
  expect(exportToMarkdown(document)).toBe(markdown);
});
