import React from "react";
import { applyLanguage } from "@/i18n";

export function LanguageBoundary({ language, children }: React.PropsWithChildren<{ language?: string }>) {
  const [appliedLanguage, setAppliedLanguage] = React.useState<string>();

  React.useLayoutEffect(() => {
    if (!language) return;

    let active = true;
    void applyLanguage(language).then(() => {
      if (active) setAppliedLanguage(language);
    });

    return () => {
      active = false;
    };
  }, [language]);

  const ready = language !== undefined && language === appliedLanguage;

  // Wait before the initial mount; thereafter hide stale copy without discarding page state.
  return (
    <div hidden={!ready} style={ready ? { display: "contents" } : undefined}>
      {appliedLanguage !== undefined ? children : null}
    </div>
  );
}
