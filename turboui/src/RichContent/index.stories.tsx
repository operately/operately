import type { Meta, StoryObj } from "@storybook/react-vite";
import { expect, waitFor } from "storybook/test";
import React from "react";
import { Page } from "../Page";
import { MentionedPersonLookupFn } from "../RichEditor/useEditor";
import { genPeople } from "../utils/storybook/genPeople";
import RichContent from "./index";
import { richTextTypographyContent } from "../demos/richTextTypography";

const meta: Meta<typeof RichContent> = {
  title: "Components/RichContent",
  component: RichContent,
  args: { taskList: { canEdit: false } },
  parameters: {
    layout: "fullscreen",
  },
  argTypes: {
    content: { control: "object" },
    className: { control: "text" },
  },
  decorators: [
    (Story) => (
      <div className="sm:mt-12">
        <Page size="medium" title={"Rich Content Examples"}>
          <div className="p-12">
            <Story />
          </div>
        </Page>
      </div>
    ),
  ],
};

export default meta;
type Story = StoryObj<typeof RichContent>;

export const Typography: Story = {
  args: { content: richTextTypographyContent, className: "text-lg", mentionedPersonLookup: async () => null },
};

export const CompactTypography: Story = {
  args: { content: richTextTypographyContent, className: "text-sm", mentionedPersonLookup: async () => null },
};

export const ImageCaptions: Story = {
  args: {
    className: "[&_.blob-image_img]:max-h-56",
    mentionedPersonLookup: async () => null,
    content: {
      type: "doc",
      content: ["landscape.jpg", ""].map((alt) => ({
        type: "paragraph",
        content: [
          {
            type: "blob",
            attrs: {
              src: "https://images.unsplash.com/photo-1500530855697-b586d89ba3ee",
              alt,
              title: "landscape.jpg",
              filetype: "image/jpeg",
              status: "uploaded",
            },
          },
        ],
      })),
    },
  },
};

export const LongDocumentWithImages: Story = {
  args: {
    mentionedPersonLookup: async () => null,
    content: {
      type: "doc",
      content: Array.from({ length: 20 }, (_, i) => ({
        type: "paragraph",
        content: [
          {
            type: "blob",
            attrs: {
              src: 'data:image/svg+xml,<svg xmlns="http://www.w3.org/2000/svg" width="800" height="480"><rect width="800" height="480" fill="teal"/><circle cx="400" cy="240" r="140" fill="lightcyan"/></svg>',
              alt: `Figure ${i + 1}`,
              filetype: "image/svg+xml",
              status: "uploaded",
              ...(i % 2 === 0 ? { width: 800, height: 480 } : {}),
            },
          },
        ],
      })),
    },
  },
  play: async ({ canvasElement }) => {
    await waitFor(() => expect(canvasElement.querySelectorAll(".blob-image img")).toHaveLength(20));
    const images: NodeListOf<HTMLImageElement> = canvasElement.querySelectorAll(".blob-image img");
    const target = images.item(14);
    const legacy = images.item(15);
    const heights = () => [target.offsetHeight, legacy.offsetHeight];
    const before = heights();
    await expect(target).not.toHaveAttribute("src");
    target.scrollIntoView({ block: "start" });
    await waitFor(() => expect(target.naturalWidth).toBe(800));
    legacy.scrollIntoView({ block: "start" });
    await waitFor(() => expect(legacy.naturalWidth).toBe(800));
    await expect(heights()).toEqual(before);
  },
};

export const ResolvedResourceLinks: Story = {
  args: {
    content: {
      type: "doc",
      content: [
        {
          type: "paragraph",
          content: [
            {
              type: "text",
              text: "Website redesign",
              marks: [{ type: "link", attrs: { href: "/acme-0abc/projects/website-xyz" } }],
            },
          ],
        },
      ],
    },
    mentionedPersonLookup: async () => null,
  },
};

// Example of a simple paragraph
const simpleParagraphContent = {
  type: "doc",
  content: [
    {
      type: "paragraph",
      content: [{ type: "text", text: "This is a simple paragraph of text rendered with the RichContent component." }],
    },
  ],
};

// Example with multiple paragraphs and formatting
const formattedContent = {
  type: "doc",
  content: [
    {
      type: "paragraph",
      content: [
        { type: "text", text: "This is a paragraph with " },
        { type: "text", marks: [{ type: "bold" }], text: "bold" },
        { type: "text", text: ", " },
        { type: "text", marks: [{ type: "italic" }], text: "italic" },
        { type: "text", text: ", and " },
        { type: "text", marks: [{ type: "bold" }, { type: "italic" }], text: "bold italic" },
        { type: "text", text: " text." },
      ],
    },
    {
      type: "paragraph",
      content: [{ type: "text", text: "This is a second paragraph." }],
    },
  ],
};

// Example with headings and lists
const complexContent = {
  type: "doc",
  content: [
    {
      type: "heading",
      attrs: { level: 2 },
      content: [{ type: "text", text: "Sample Heading" }],
    },
    {
      type: "paragraph",
      content: [{ type: "text", text: "Here's a paragraph under a heading." }],
    },
    {
      type: "bulletList",
      content: [
        {
          type: "listItem",
          content: [
            {
              type: "paragraph",
              content: [{ type: "text", text: "First bullet item" }],
            },
          ],
        },
        {
          type: "listItem",
          content: [
            {
              type: "paragraph",
              content: [{ type: "text", text: "Second bullet item" }],
            },
          ],
        },
      ],
    },
  ],
};

const people = genPeople(3);

const mentionedPersonLookup: MentionedPersonLookupFn = async (id: string) => {
  return new Promise((resolve) => {
    resolve(people.find((person) => person.id === id) || null);
  });
};

// Simple paragraph story
export const SimpleParagraph: Story = {
  args: {
    content: simpleParagraphContent,
    mentionedPersonLookup,
  },
};

// Formatted text story
export const FormattedText: Story = {
  args: {
    content: formattedContent,
    mentionedPersonLookup,
  },
};

// Complex content story
export const ComplexContent: Story = {
  args: {
    content: complexContent,
    mentionedPersonLookup,
  },
};

// Story with custom class
export const WithCustomClass: Story = {
  args: {
    content: formattedContent,
    className: "custom-rich-content p-4 bg-gray-100 rounded",
    mentionedPersonLookup,
  },
};

// Empty content
export const EmptyContent: Story = {
  args: {
    content: {
      type: "doc",
      content: [{ type: "paragraph" }],
    },
  },
};

function personToMention(person: { id: string; fullName: string }) {
  return {
    type: "mention",
    attrs: {
      id: person.id,
      label: person.fullName,
    },
  };
}

// Content with mentioned people
export const WithMentions: Story = {
  args: {
    mentionedPersonLookup,
    content: {
      type: "doc",
      content: [
        {
          type: "paragraph",
          content: [
            { type: "text", text: "This paragraph mentions " },
            personToMention(people[0]!),
            { type: "text", text: " and " },
            personToMention(people[1]!),
            { type: "text", text: " who are working on the project." },
          ],
        },
        {
          type: "paragraph",
          content: [
            { type: "text", text: "Another team member, " },
            personToMention(people[2]!),
            { type: "text", text: ", will join next week." },
          ],
        },
      ],
    },
  },
};

const tasksContent = {
  type: "doc",
  content: [
    {
      type: "taskList",
      content: [
        {
          type: "taskItem",
          attrs: { checked: true },
          content: [{ type: "paragraph", content: [{ type: "text", text: "Draft the announcement" }] }],
        },
        {
          type: "taskItem",
          attrs: { checked: false },
          content: [
            { type: "paragraph", content: [{ type: "text", text: "Review before publishing" }] },
            {
              type: "taskList",
              content: [
                {
                  type: "taskItem",
                  attrs: { checked: false },
                  content: [{ type: "paragraph", content: [{ type: "text", text: "Check the links" }] }],
                },
              ],
            },
          ],
        },
      ],
    },
  ],
};

export const TaskLists: Story = {
  args: {
    content: tasksContent,
    mentionedPersonLookup: async () => null,
    taskList: {
      canEdit: true,
      onChange: async () => {
        await new Promise((resolve) => setTimeout(resolve, 800));
      },
    },
  },
};

export const TaskListsWithoutEditPermission: Story = {
  args: { content: tasksContent, mentionedPersonLookup: async () => null },
};

export const TaskListSaveFailure: Story = {
  args: {
    ...TaskLists.args,
    taskList: {
      canEdit: true,
      onChange: async () => {
        throw new Error("Save failed");
      },
    },
  },
};
