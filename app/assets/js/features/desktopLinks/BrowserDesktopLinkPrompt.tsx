import React from "react";
import { DesktopLinkPromptBanner } from "turboui";
import { useDesktopLinkPrompt } from "./index";

export function BrowserDesktopLinkPrompt() {
  const prompt = useDesktopLinkPrompt();
  return prompt ? <DesktopLinkPromptBanner {...prompt} /> : null;
}
