/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React from "react";
import axios from "axios";
import Api, { type InviteLink } from "@/api";
import { queryClient } from "@/api/queryClient";
import { QueryClientProvider } from "@tanstack/react-query";
import * as Pages from "@/components/Pages";
import { act, renderHook, waitFor } from "@/__tests__/renderHook";
import { companyInviteLinkQueryOptions } from "@/models/invitations";
import { InvitePeoplePage, showErrorToast } from "turboui";
import PageModule from "./index";

jest.mock("axios");
jest.mock("@/api/staleClient", () => ({ handleStaleClientError: jest.fn() }));
jest.mock("@/components/Pages", () => ({ useLoadedData: jest.fn() }));
jest.mock("@/routes/useCompanyLoaderData", () => ({ useCompanyLoaderData: () => ({ company: { name: "Company" } }) }));
jest.mock("@/routes/paths", () => ({
  usePaths: () => ({
    companyAdminPath: () => "/admin",
    companyManagePeoplePath: () => "/people",
    companyManagePeopleAddPeoplePath: () => "/add-people",
  }),
}));
jest.mock("turboui", () => ({ InvitePeoplePage: jest.fn(() => null), showErrorToast: jest.fn() }));

const inviteLink: InviteLink = {
  __typename: "invite_link",
  id: "original-link",
  token: "original",
  isActive: true,
  allowedDomains: [],
};
const otherLink: InviteLink = {
  ...inviteLink,
  id: "other-link",
  token: "other",
  allowedDomains: ["other.example"],
};
const invalidDomainError = {
  isAxiosError: true,
  response: {
    status: 400,
    data: { message: "Invalid domain", details: { code: "invalid_invite_link_domains" } },
  },
};
const { Page } = PageModule;
const wrapper = ({ children }: React.PropsWithChildren) => (
  <QueryClientProvider client={queryClient}>
    <Page />
    {children}
  </QueryClientProvider>
);
function props() {
  const calls = jest.mocked(InvitePeoplePage).mock.calls;
  const latest = calls[calls.length - 1];
  if (!latest) throw new Error("Invite page has not rendered");
  return latest[0];
}
async function loadCompanyInviteLink(companyId: string, inviteLink: InviteLink) {
  Api.default.setHeaders({ "x-company-id": companyId });
  jest.mocked(axios.post).mockResolvedValue({ data: { inviteLink } });
  jest.mocked(Pages.useLoadedData).mockReturnValue(await PageModule.loader({ params: {}, request: {} }));
}

beforeEach(async () => {
  queryClient.clear();
  jest.clearAllMocks();
  Api.default.setBasePath("/api/v2");
  jest.mocked(axios.isAxiosError).mockImplementation(jest.requireActual("axios").isAxiosError);
  await loadCompanyInviteLink("company", inviteLink);
});
afterEach(() => queryClient.clear());

it("shows the reset token even if the subsequent refresh fails", async () => {
  renderHook(() => null, { initialProps: undefined, wrapper });
  jest
    .mocked(axios.post)
    .mockResolvedValueOnce({ data: { inviteLink: { ...inviteLink, token: "new" } } })
    .mockRejectedValue(new Error("Refresh failed"));
  await act(async () => {
    await props().onResetLink();
  });
  await waitFor(() => expect(props().invitationLink).toBe(`${window.location.origin}/join/new`));
  expect(showErrorToast).not.toHaveBeenCalled();
});

it("keeps domain restriction editing enabled until domains are saved", async () => {
  renderHook(() => null, { initialProps: undefined, wrapper });
  await act(async () => {
    await props().domainRestriction?.onToggle?.(true);
  });
  expect(props().domainRestriction?.enabled).toBe(true);
  const updated = { ...inviteLink, allowedDomains: ["example.com"] };
  jest.mocked(axios.post).mockResolvedValue({ data: { inviteLink: updated } });
  await act(async () => {
    await props().domainRestriction?.onChange?.("example.com");
  });
  await waitFor(() => expect(props().domainRestriction).toMatchObject({ enabled: true, value: "example.com" }));
});

it("keeps domain restrictions off when clearing them succeeds but the refresh fails", async () => {
  queryClient.setQueryData(companyInviteLinkQueryOptions({}).queryKey, {
    inviteLink: { ...inviteLink, allowedDomains: ["example.com"] },
  });
  renderHook(() => null, { initialProps: undefined, wrapper });
  expect(props().domainRestriction?.enabled).toBe(true);

  jest
    .mocked(axios.post)
    .mockResolvedValueOnce({ data: { inviteLink } })
    .mockRejectedValueOnce(new Error("Refresh failed"));
  await act(async () => {
    await props().domainRestriction?.onToggle?.(false);
  });

  await waitFor(() => expect(props().domainRestriction).toMatchObject({ enabled: false, value: "" }));
});

it.each(["before", "after"] as const)(
  "keeps the new company's domains when navigation happens %s a rejection",
  async (when) => {
    queryClient.setQueryData(companyInviteLinkQueryOptions({}).queryKey, {
      inviteLink: { ...inviteLink, allowedDomains: ["original.example"] },
    });
    const { rerender } = renderHook(() => null, { initialProps: undefined, wrapper });
    const response = Promise.withResolvers<never>();
    jest.mocked(axios.post).mockReturnValueOnce(response.promise);
    let save: Promise<void> | void;
    await act(async () => {
      save = props().domainRestriction?.onChange?.("person@example.com");
    });

    const rejectSave = () =>
      act(async () => {
        response.reject(invalidDomainError);
        await save;
      });
    if (when === "after") {
      await rejectSave();
      expect(props().domainRestriction?.error).toBe(invalidDomainError.response.data.message);
    }

    await loadCompanyInviteLink("other-company", otherLink);
    rerender(undefined);
    if (when === "before") await rejectSave();

    expect(props().domainRestriction).toMatchObject({ enabled: true, value: "other.example", error: undefined });
  },
);

it("rolls back failed link and domain toggles", async () => {
  renderHook(() => null, { initialProps: undefined, wrapper });
  jest.mocked(axios.post).mockRejectedValue(new Error("Failed"));
  await act(async () => {
    await props().onToggleLink?.(false);
  });
  expect(props().linkEnabled).toBe(true);
  await act(async () => {
    await props().domainRestriction?.onToggle?.(true);
  });
  expect(props().domainRestriction?.enabled).toBe(false);
  expect(showErrorToast).toHaveBeenCalledTimes(2);
});
