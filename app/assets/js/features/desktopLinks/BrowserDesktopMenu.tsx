import React from "react";

import { BrowserDesktopLinkMenu } from "turboui";
import { useBrowserDesktopLinks } from "./index";

export function BrowserDesktopMenu() {
  const links = useBrowserDesktopLinks();
  if (!links) return null;

  return (
    <div className="fixed bottom-4 right-4 z-20">
      <BrowserDesktopLinkMenu {...links} />
    </div>
  );
}
