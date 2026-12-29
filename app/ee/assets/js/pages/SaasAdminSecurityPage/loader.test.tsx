/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React from "react";
import axios from "axios";
import { QueryClientProvider } from "@tanstack/react-query";
import { act, renderHook } from "@/__tests__/renderHook";
import { queryClient } from "@/api/queryClient";
import * as AdminApi from "@/ee/admin_api";
import { useUpdateSecurityLimits } from "@/ee/models/securityLimitsLifecycle";
import { loader } from "./loader";

jest.mock("axios");
jest.mock("@/ee/admin_api/staleClient", () => ({ handleStaleClientError: jest.fn() }));
jest.mock("@/components/Pages", () => ({}));

beforeEach(() => {
  jest.resetAllMocks();
  AdminApi.default.default.setBasePath("/admin/api/v1");
});
afterEach(() => queryClient.clear());

it("stops after the first denied admin request", async () => {
  const denied = { response: { status: 401 } };
  jest.mocked(axios.get).mockRejectedValue(denied);
  await expect(loader()).rejects.toBe(denied);
  expect(axios.get).toHaveBeenCalledTimes(1);
});

it("loads the latest limits on reentry after a stale save", async () => {
  const key = AdminApi.getSecurityLimitsQueryKey({});
  queryClient.setQueryData(AdminApi.getSecurityAlertSettingsQueryKey({}), { enabled: false, recipients: [] });
  queryClient.setQueryData(key, { limits: { version: 1 } });
  const conflict = { response: { status: 400 } };
  jest.mocked(axios.post).mockRejectedValue(conflict);
  const { result } = renderHook(useUpdateSecurityLimits, {
    initialProps: undefined,
    wrapper: ({ children }) => <QueryClientProvider client={queryClient}>{children}</QueryClientProvider>,
  });

  await act(async () => {
    const input = {
      expectedVersion: 1,
      requestsPerIp: 750,
      requestsPerAccount: 300,
      distinctFailures: 50,
      adminDenials: 3,
      internalNetworkBlocks: 2,
    };
    await expect(result.current.mutateAsync(input)).rejects.toBe(conflict);
  });

  expect(axios.get).not.toHaveBeenCalled();
  jest.mocked(axios.get).mockResolvedValue({ data: { limits: { version: 2 } } });
  await loader();
  expect(queryClient.getQueryData(key)).toEqual({ limits: { version: 2 } });
  expect(axios.get).toHaveBeenCalledTimes(1);
});
