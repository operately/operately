import React from "react";
import type { Meta, StoryObj } from "@storybook/react-vite";

import { BrowserDesktopLinkMenu } from "./index";

const meta = {
  title: "Internal/BrowserDesktopLinkMenu",
  component: BrowserDesktopLinkMenu,
  args: { alwaysOpen: false, onOpen: () => undefined, onTogglePreference: () => undefined },
} satisfies Meta<typeof BrowserDesktopLinkMenu>;

export default meta;

export const Default: StoryObj<typeof meta> = {
  render: (args) => {
    const [alwaysOpen, setAlwaysOpen] = React.useState(args.alwaysOpen);
    return (
      <BrowserDesktopLinkMenu {...args} alwaysOpen={alwaysOpen} onTogglePreference={() => setAlwaysOpen(!alwaysOpen)} />
    );
  },
};
