import type { Meta, StoryObj } from "@storybook/react-vite";

import { DocsAndFilesTab } from "./index";

const meta = {
  title: "Components/DocsAndFiles",
  component: DocsAndFilesTab,
} satisfies Meta<typeof DocsAndFilesTab>;

export default meta;
type Story = StoryObj<typeof meta>;

export const FileAndLinkIcons: Story = {
  args: {
    title: "Docs & Files",
    className: "bg-surface-base p-4",
    items: [
      { id: "1", name: "Demo recording", type: "file", fileKind: "video", link: "#" },
      { id: "2", name: "Design reference", type: "link", link: "#" },
      { id: "3", name: "Project brief", type: "document", link: "#" },
      {
        id: "4",
        name: "Launch recap",
        type: "file",
        fileKind: "video",
        link: "#",
        thumbnail: {
          url: "https://images.unsplash.com/photo-1500530855697-b586d89ba3ee?w=100&h=56&fit=crop",
          alt: "Launch recap",
          width: 100,
          height: 56,
        },
      },
    ],
  },
};
