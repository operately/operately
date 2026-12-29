import * as React from "react";

import { resolveEffectiveLanguage } from "@/i18n/languages";
import { useMe } from "@/contexts/CurrentCompanyContext";
import { LanguageBoundary } from "./LanguageBoundary";

export function LanguageProvider({ children }: { children: React.ReactNode }) {
  const me = useMe();
  const language = resolveEffectiveLanguage(me?.language);

  return <LanguageBoundary language={language}>{children}</LanguageBoundary>;
}
