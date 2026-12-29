import i18n from "i18next";
import { initReactI18next, setI18n } from "react-i18next";
import type { TOptions } from "i18next";
import { i18nOptions } from "turboui";

import { handleDynamicImportError } from "./api/staleClient";
import en from "./generated/locales/en.json";
import { DEFAULT_LANGUAGE, resolveEffectiveLanguage, SUPPORTED_LANGUAGES } from "./i18n/languages";

// The app and TurboUI install separate package types but share this runtime setting.
declare module "i18next" {
  interface CustomTypeOptions {
    returnNull: false;
  }
}

const FORMAT_MESSAGES = {
  intlDateTime: "{{val, datetime}}",
  intlRelativeDateTime: "{{val, relativetime}}",
};

const englishResources = {
  ...en,
  ...FORMAT_MESSAGES,
};

const loadCatalog = {
  de: () => import("./generated/locales/de.json"),
  es: () => import("./generated/locales/es.json"),
  fr: () => import("./generated/locales/fr.json"),
  "pt-BR": () => import("./generated/locales/pt-BR.json"),
  ru: () => import("./generated/locales/ru.json"),
};

i18n.use(initReactI18next);

if (!i18n.isInitialized) {
  i18n.init({
    ...i18nOptions,
    supportedLngs: [...SUPPORTED_LANGUAGES],
    resources: { en: { translation: englishResources } },
  });
} else {
  i18n.addResourceBundle("en", "translation", englishResources, true, true);
  i18n.options.supportedLngs = [...SUPPORTED_LANGUAGES];
}

setI18n(i18n);

let pending: { language: string; promise: Promise<void> } | undefined;

export function applyLanguage(language: string): Promise<void> {
  const next = resolveEffectiveLanguage(language);
  if (pending?.language === next) return pending.promise;

  // Even choosing the current language supersedes any import still in flight.
  pending = undefined;
  if (next === DEFAULT_LANGUAGE || i18n.hasResourceBundle(next, "translation")) {
    return switchLanguage(next);
  }

  const promise: Promise<void> = loadCatalog[next]().then(
    (catalog) => {
      if (pending?.promise !== promise) return;
      pending = undefined;
      i18n.addResourceBundle(next, "translation", { ...catalog.default, ...FORMAT_MESSAGES });
      return switchLanguage(next);
    },
    (error: unknown) => {
      if (pending?.promise !== promise) return;
      pending = undefined;
      console.warn("Could not load language catalog", next, error);
      void handleDynamicImportError(error);
      return switchLanguage(DEFAULT_LANGUAGE);
    },
  );
  pending = { language: next, promise };
  return promise;
}

async function switchLanguage(language: string) {
  if (i18n.language !== language) await i18n.changeLanguage(language);
}

export function tn(singular: string, plural: string, count: number, options: TOptions = {}) {
  return i18n.t(singular, {
    count,
    defaultValue: count === 1 ? singular : plural,
    defaultValue_other: plural,
    ...options,
  });
}

export function translationText(value: string | null | undefined): string {
  return value ?? "";
}

export default i18n;
