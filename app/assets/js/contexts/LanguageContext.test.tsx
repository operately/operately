/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import { act, renderHook } from "@/__tests__/renderHook";
import { applyLanguage } from "@/i18n";
import { useMe } from "@/contexts/CurrentCompanyContext";
import { LanguageProvider } from "./LanguageContext";

jest.mock("@/i18n", () => ({ applyLanguage: jest.fn(() => Promise.resolve()) }));
jest.mock("@/contexts/CurrentCompanyContext", () => ({ useMe: jest.fn() }));

beforeEach(() => {
  jest.clearAllMocks();
});

function renderProvider(child = jest.fn(() => null)) {
  return renderHook(child, { initialProps: undefined, wrapper: LanguageProvider });
}

it.each(["en", "pt-BR", "de", "ru", "fr", "es"])("applies the saved %s preference", async (language) => {
  jest.mocked(useMe).mockReturnValue({ language } as ReturnType<typeof useMe>);

  await act(async () => {
    renderProvider();
  });

  expect(applyLanguage).toHaveBeenCalledWith(language);
});

it.each([null, "nl"])("uses English for a missing or unsupported preference (%s)", async (language) => {
  jest.mocked(useMe).mockReturnValue({ language } as ReturnType<typeof useMe>);

  await act(async () => {
    renderProvider();
  });

  expect(applyLanguage).toHaveBeenCalledWith("en");
});

it("waits for the initial catalog and ignores a superseded preference", async () => {
  const child = jest.fn(() => null);
  const pending = Promise.withResolvers<void>();
  jest.mocked(applyLanguage).mockReturnValueOnce(pending.promise);
  jest.mocked(useMe).mockReturnValue({ language: "de" } as ReturnType<typeof useMe>);
  const { rerender } = renderProvider(child);
  expect(applyLanguage).toHaveBeenCalledWith("de");
  expect(child).not.toHaveBeenCalled();

  jest.mocked(useMe).mockReturnValue({ language: "pt-BR" } as ReturnType<typeof useMe>);
  await act(async () => rerender(undefined));
  expect(applyLanguage).toHaveBeenCalledWith("pt-BR");
  expect(child).toHaveBeenCalledTimes(1);

  await act(async () => pending.resolve());
  expect(child).toHaveBeenCalledTimes(1);
});
