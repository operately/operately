/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import { i18n, applyLanguage, setupTestCatalog } from "@/__tests__/i18n";
import { toImportPageRun } from ".";

jest.mock("@/routes/paths", () => ({ Paths: {} }));
jest.mock("./transferQueries", () => ({}));
jest.mock("./transferLifecycle", () => ({}));

setupTestCatalog();
const originalConfig = window.appConfig;
const message =
  "This package was exported from Operately {{manifestVersion}}, but this instance is running {{currentVersion}}. The import failure may be related to version differences.";
const run = {
  __typename: "company_import_run" as const,
  id: "import-1",
  status: "failed",
  manifestSummary: { operatelyVersion: "1.0" },
  insertedAt: "2026-09-25T12:00:00Z",
};

beforeEach(() => {
  window.appConfig = { ...originalConfig, version: "2.0" };
});

afterEach(() => {
  window.appConfig = originalConfig;
});

const englishWarning =
  "This package was exported from Operately 1.0, but this instance is running 2.0. The import failure may be related to version differences.";
const portugueseWarning =
  "Este pacote foi exportado do Operately 1.0, mas esta instância está na versão 2.0. A falha na importação pode estar relacionada às diferenças de versão.";

it.each([
  ["en", false, englishWarning],
  ["en", true, "Translated warning: 2.0 / 1.0"],
  ["pt-BR", false, portugueseWarning],
])("uses catalog copy for import version warnings: %s / substituted=%s", async (language, substituted, warning) => {
  if (substituted) {
    i18n.addResourceBundle(
      "en",
      "translation",
      { [message]: "Translated warning: {{currentVersion}} / {{manifestVersion}}" },
      true,
      true,
    );
  }
  await applyLanguage(language);
  const result = toImportPageRun(run);
  expect(result.showVersionWarning).toBe(true);
  expect(result.versionWarning).toBe(warning);
  expect(result.manifestSummary).toEqual(run.manifestSummary);
});

it("falls back to English when the Portuguese import version warning is missing", async () => {
  await applyLanguage("pt-BR");
  i18n.removeResourceBundle("pt-BR", "translation");
  expect(toImportPageRun(run).versionWarning).toBe(englishWarning);
});

it("only shows a version warning for failed imports from a different version", () => {
  expect(toImportPageRun({ ...run, status: "completed" }).showVersionWarning).toBe(false);
  expect(toImportPageRun({ ...run, manifestSummary: { operatelyVersion: "2.0" } }).showVersionWarning).toBe(false);
});
