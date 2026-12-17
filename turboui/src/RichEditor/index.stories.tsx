import type { Meta, StoryObj } from "@storybook/react-vite";
import { expect, userEvent, waitFor, within } from "storybook/test";
import React from "react";
import { Editor, useEditor } from "./index";
import { createMockRichEditorHandlers } from "../utils/storybook/richEditor";
import { PrimaryButton } from "../Button";
import { richTextTypographyContent } from "../demos/richTextTypography";

const meta: Meta<typeof Editor> = {
  title: "Components/RichEditor",
  component: Editor,
  decorators: [
    (Story) => (
      <div className="max-w-4xl mx-auto my-20 bg-surface-base h-[500px] rounded-lg shadow-lg p-12">
        <Story />
      </div>
    ),
  ],
};
export default meta;

type Story = StoryObj<typeof Editor>;

async function openMarkdownHelp({ canvasElement }: { canvasElement: HTMLElement }) {
  const canvas = within(canvasElement);
  const body = within(canvasElement.ownerDocument.body);
  const more = canvas.queryByRole("button", { name: "More formatting options" });
  if (more) await userEvent.click(more);
  await userEvent.click(body.getByRole("button", { name: "Markdown shortcuts" }));

  const dialog = body.getByRole("dialog", { name: "Markdown shortcuts" });
  await expect(dialog).toBeVisible();
  await waitFor(() => {
    const bounds = dialog.getBoundingClientRect();
    expect(bounds.width).toBeGreaterThan(0);
    expect(bounds.left).toBeGreaterThanOrEqual(0);
    expect(bounds.right).toBeLessThanOrEqual(window.innerWidth);
    expect(bounds.top).toBeGreaterThanOrEqual(0);
    expect(bounds.bottom).toBeLessThanOrEqual(window.innerHeight);
    expect(dialog.scrollWidth).toBeLessThanOrEqual(dialog.clientWidth);
  });
}

export const Default: Story = {
  render: () => {
    const editor = useEditor({
      placeholder: "Type something...",
      handlers: createMockRichEditorHandlers(),
    });

    return <Editor editor={editor} />;
  },
};

export const NarrowToolbar: Story = {
  ...Default,
  decorators: [
    (Story) => (
      <div className="w-[462px] max-w-full resize-x overflow-auto">
        <Story />
      </div>
    ),
  ],
};

export const Typography: Story = {
  render: () => {
    const editor = useEditor({ content: richTextTypographyContent, handlers: createMockRichEditorHandlers() });
    return <Editor editor={editor} className="text-lg" />;
  },
};

export const ResourceReferences: Story = {
  parameters: {
    docs: {
      description: { story: "Type # followed by at least two characters to search for goals, projects, and tasks." },
    },
  },
  render: () => {
    const handlers = React.useMemo(() => {
      const handlers = createMockRichEditorHandlers();
      handlers.resourceSearch = async (query) =>
        [
          { id: "goal", title: "Launch goal", type: "goal" as const, context: "Planning", url: "/acme/goals/goal" },
          {
            id: "project",
            title: "Website launch",
            type: "project" as const,
            context: "Marketing",
            url: "/acme/projects/project",
          },
          {
            id: "task",
            title: "Publish announcement",
            type: "task" as const,
            context: "Website launch",
            url: "/acme/tasks/task",
          },
        ].filter((item) => item.title.toLowerCase().includes(query.toLowerCase()));
      handlers.resolveResourceLinks = async (urls) => urls.map((url) => ({ url, title: "Website launch" }));
      return handlers;
    }, []);
    const editor = useEditor({ content: "<p>Depends on </p>", handlers });
    return <Editor editor={editor} />;
  },
};

export const ResourceReferencesLongList: Story = {
  render: () => {
    const handlers = React.useMemo(() => {
      const handlers = createMockRichEditorHandlers();
      handlers.resourceSearch = async () =>
        Array.from({ length: 15 }, (_, index) => ({
          id: `task-${index}`,
          title: `Work item ${index + 1}`,
          type: "task" as const,
          context: "Website launch",
          url: `/acme/tasks/task-${index}`,
        }));
      return handlers;
    }, []);
    const editor = useEditor({ handlers });
    return <Editor editor={editor} />;
  },
};

export const MarkdownShortcuts: Story = {
  render: () => {
    const editor = useEditor({ handlers: createMockRichEditorHandlers() });
    return <Editor editor={editor} />;
  },
  play: openMarkdownHelp,
};

export const DarkMarkdownShortcuts: Story = {
  ...MarkdownShortcuts,
  globals: { theme: "dark" },
  play: openMarkdownHelp,
};

export const WithContent: Story = {
  render: () => {
    const editor = useEditor({
      placeholder: "Type something...",
      content: {
        type: "doc",
        content: [
          {
            type: "paragraph",
            content: [
              {
                type: "text",
                text: "This is a paragraph with some text.",
              },
            ],
          },
        ],
      },
      handlers: createMockRichEditorHandlers(),
    });

    return <Editor editor={editor} />;
  },
};

export const MermaidDiagram: Story = {
  parameters: {
    docs: {
      description: {
        story:
          "Use the diagram toolbar action, paste a complete ```mermaid block, or type ```mermaid followed by a space.",
      },
    },
  },
  render: () => {
    const editor = useEditor({
      content: {
        type: "doc",
        content: [
          { type: "paragraph", content: [{ type: "text", text: "The diagram follows this paragraph." }] },
          {
            type: "codeBlock",
            attrs: { language: "mermaid" },
            content: [
              {
                type: "text",
                text: "flowchart LR\n  Idea --> Plan\n  Plan --> Launch",
              },
            ],
          },
          { type: "paragraph", content: [{ type: "text", text: "This paragraph follows the diagram." }] },
        ],
      },
      handlers: createMockRichEditorHandlers(),
    });

    return <Editor editor={editor} />;
  },
};

export const DarkMermaidDiagram: Story = {
  ...MermaidDiagram,
  globals: { theme: "dark" },
};

export const NestedMermaidDiagrams: Story = {
  render: () => {
    const diagramContent = [
      { type: "paragraph", content: [{ type: "text", text: "Before the diagram." }] },
      {
        type: "codeBlock",
        attrs: { language: "mermaid" },
        content: [{ type: "text", text: "flowchart LR\n  Draft --> Review" }],
      },
      { type: "paragraph", content: [{ type: "text", text: "After the diagram." }] },
    ];
    const editor = useEditor({
      content: {
        type: "doc",
        content: [
          { type: "bulletList", content: [{ type: "listItem", content: diagramContent }] },
          { type: "blockquote", content: diagramContent },
          {
            type: "table",
            content: [{ type: "tableRow", content: [{ type: "tableCell", content: diagramContent }] }],
          },
        ],
      },
      handlers: createMockRichEditorHandlers(),
    });

    return <Editor editor={editor} />;
  },
};

export const Headings: Story = {
  render: () => {
    const editor = useEditor({
      content: "<h2>Heading 2</h2><h3>Heading 3</h3><h4>Heading 4</h4><p></p>",
      handlers: createMockRichEditorHandlers(),
    });

    return <Editor editor={editor} />;
  },
};

export const CompactHeadings: Story = {
  render: () => {
    const editor = useEditor({
      content: "<h2>Heading 2</h2><h3>Heading 3</h3><h4>Heading 4</h4><p></p>",
      handlers: createMockRichEditorHandlers(),
    });

    return <Editor editor={editor} compactToolbar />;
  },
};

export const WithLocalDraft: Story = {
  parameters: {
    docs: {
      description: {
        story:
          "Direct useEditor consumers should pass a stable localDraft key and clear it only after confirmed save success.",
      },
    },
  },
  render: () => {
    const [savedContent, setSavedContent] = React.useState<any>(null);
    const editor = useEditor({
      placeholder: "Type something, refresh Storybook, and reopen this story...",
      handlers: createMockRichEditorHandlers(),
      localDraft: { key: "storybook:rich-editor:local-draft" },
    });

    const save = async () => {
      setSavedContent(editor.getJson());
      editor.clearLocalDraft();
    };

    return (
      <div className="space-y-3">
        <Editor editor={editor} />
        <PrimaryButton size="sm" onClick={save}>
          Save
        </PrimaryButton>
        {savedContent && <div className="text-xs text-content-dimmed">Saved in story state</div>}
      </div>
    );
  },
};

export const TaskLists: Story = {
  render: () => {
    const editor = useEditor({
      handlers: createMockRichEditorHandlers(),
      content: {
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
      },
    });
    return <Editor editor={editor} />;
  },
};

export const ResourceLinkTitles: Story = {
  render: () => {
    const handlers = React.useMemo(
      () => ({
        ...createMockRichEditorHandlers(),
        resolveResourceLinks: async (urls: string[]) => {
          await new Promise((resolve) => setTimeout(resolve, 600));
          return urls
            .filter((url) => url.endsWith("/projects/website"))
            .map((url) => ({ url, title: "Website launch" }));
        },
      }),
      [],
    );
    const editor = useEditor({
      handlers,
      content: `<p><a href="${window.location.origin}/acme/projects/website">${window.location.origin}/acme/projects/website</a></p>`,
    });
    return <Editor editor={editor} />;
  },
};
