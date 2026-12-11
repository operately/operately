import React from "react";
import type { Meta, StoryObj } from "@storybook/react-vite";

import { DesktopLinkPromptBanner } from "./index";

const meta = {
  title: "Internal/DesktopLinkPromptBanner",
  component: DesktopLinkPromptBanner,
  parameters: { layout: "fullscreen" },
  args: { onOpenDesktop: () => undefined, onKeepBrowser: () => undefined },
} satisfies Meta<typeof DesktopLinkPromptBanner>;

export default meta;

export const Default: StoryObj<typeof meta> = {
  render: (args) => {
    const [chosen, setChosen] = React.useState(false);
    if (chosen) return null;

    return (
      <DesktopLinkPromptBanner
        onOpenDesktop={() => {
          args.onOpenDesktop();
          setChosen(true);
        }}
        onKeepBrowser={() => {
          args.onKeepBrowser();
          setChosen(true);
        }}
      />
    );
  },
};
