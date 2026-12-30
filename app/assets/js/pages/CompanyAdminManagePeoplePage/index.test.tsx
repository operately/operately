/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import { act, renderHook } from "@/__tests__/renderHook";
import { i18n, applyLanguage, setupTestCatalog } from "@/__tests__/i18n";
import page from "./index";
import { CompanyAdminManagePeoplePage, showErrorToast } from "turboui";

jest.mock("./loader", () => ({
  useLoadedData: () => mockLoadedData,
}));
jest.mock("@/contexts/CurrentCompanyContext", () => ({ useMe: () => ({ id: "me" }) }));
jest.mock("@/routes/paths", () => ({ usePaths: () => mockPaths, includesId: () => true }));
jest.mock("turboui", () => ({ CompanyAdminManagePeoplePage: jest.fn(() => null), showErrorToast: jest.fn() }));
jest.mock("@/models/companies", () => ({
  useRemoveCompanyMember: () => ({}),
  useNewInvitationToken: () => ({ mutateAsync: mockCreateInvite }),
  useConvertMemberToGuest: () => ({}),
  useUpdateMembersPermissions: () => ({}),
}));
jest.mock("@/models/people", () => ({ hasValidInvite: () => true, hasInvitationExpired: () => false }));

const mockCreateInvite = jest.fn();
const mockPaths = {
  companyAdminPath: () => "/admin",
  invitePeoplePath: () => "/invite",
  profilePath: () => "/profile",
  profileEditPath: () => "/profile/edit",
};
const mockInviteLink = { expiresAt: "" };
const mockLoadedData = {
  company: { name: "Company", permissions: {} },
  invitedPeople: [{ id: "invitee", fullName: "Invitee", inviteLink: mockInviteLink }],
  currentMembers: [],
  guests: [],
};

setupTestCatalog();

afterEach(() => {
  jest.useRealTimers();
});

it.each([
  ["en", false, 1, "1 minute"],
  ["en", false, 2, "2 minutes"],
  ["en", true, 1, "Translated minute"],
  ["en", true, 2, "Translated 2 minutes"],
  ["pt-BR", false, 1, "1 minute"],
  ["pt-BR", false, 2, "2 minutes"],
])(
  "looks up invitation expiry plurals and falls back to English: %s / %s / %i",
  async (language, substituted, minutes, expected) => {
    jest.useFakeTimers().setSystemTime(new Date("2026-09-25T12:00:00Z"));
    mockInviteLink.expiresAt = new Date(Date.now() + minutes * 60_000).toISOString();
    if (substituted) {
      i18n.addResourceBundle(
        "en",
        "translation",
        {
          "1 minute_one": "Translated minute",
          "1 minute_other": "Translated {{count}} minutes",
        },
        true,
        true,
      );
    }
    await applyLanguage(language);
    // Simulate missing Portuguese forms without changing the reviewed catalog.
    i18n.removeResourceBundle("pt-BR", "translation");
    renderHook(() => null, { initialProps: undefined, wrapper: page.Page });
    const props = jest.mocked(CompanyAdminManagePeoplePage).mock.calls.at(-1)?.[0];
    expect(props?.invitedPeople[0]?.expiresIn).toBe(expected);
    expect(props?.invitedPeople[0]?.fullName).toBe("Invitee");
  },
);

it("updates navigation when the language changes while mounted", async () => {
  mockInviteLink.expiresAt = new Date(Date.now() + 30_000).toISOString();
  i18n.addResourceBundle(
    "pt-BR",
    "translation",
    {
      "Company Administration": "Administração da empresa",
      "less than a minute": "menos de um minuto",
    },
    true,
    true,
  );
  renderHook(() => null, { initialProps: undefined, wrapper: page.Page });
  const props = () => jest.mocked(CompanyAdminManagePeoplePage).mock.calls.at(-1)?.[0];
  expect(props()?.navigationItems[0]?.label).toBe("Company Administration");

  await act(async () => {
    await applyLanguage("pt-BR");
  });

  expect(props()?.navigationItems[0]?.label).toBe("Administração da empresa");
  expect(props()?.invitedPeople[0]?.expiresIn).toBe("menos de um minuto");
});

it("explains a rate-limited resend without reporting that an email was sent", async () => {
  await applyLanguage("en");
  mockCreateInvite.mockRejectedValueOnce({ isAxiosError: true, response: { status: 429 } });
  renderHook(() => null, { initialProps: undefined, wrapper: page.Page });
  const props = jest.mocked(CompanyAdminManagePeoplePage).mock.calls.at(-1)?.[0];
  await expect(props?.onReissueInvitation("invitee")).rejects.toMatchObject({ response: { status: 429 } });
  expect(showErrorToast).toHaveBeenCalledWith("Error", "Too many requests. Try again in a minute.");
});
