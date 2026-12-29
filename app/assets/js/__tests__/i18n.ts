import i18n, { applyLanguage } from "@/i18n";
import { SUPPORTED_LANGUAGES } from "@/i18n/languages";
import { act } from "react";

// Restore the startup state so overrides and lazy catalogs do not leak between tests.
export function setupTestCatalog() {
  const english = { ...i18n.getResourceBundle("en", "translation") };

  afterEach(async () => {
    for (const language of SUPPORTED_LANGUAGES) {
      i18n.removeResourceBundle(language, "translation");
    }
    i18n.addResourceBundle("en", "translation", english);
    await act(async () => {
      await applyLanguage("en");
    });
  });
}

export { i18n, applyLanguage };
