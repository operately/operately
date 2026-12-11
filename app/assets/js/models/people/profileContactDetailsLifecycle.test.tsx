/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React from "react";
import axios from "axios";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";

import Api, { ProfileContactMethod } from "@/api";
import { act, renderHook, waitFor } from "@/__tests__/renderHook";
import { useSaveProfileContactDetails } from "./profileContactDetailsLifecycle";

jest.mock("axios");
jest.mock("turboui", () => ({ showErrorToast: jest.fn() }));
jest.mock("react-i18next", () => ({ useTranslation: () => ({ t: (key: string) => key }) }));
jest.mock("@/api/staleClient", () => ({ handleStaleClientError: jest.fn() }));

test.each([true, false])("shows the new order before saving and reconciles after success=%s", async (success) => {
  jest.clearAllMocks();
  Api.default.setBasePath("/api/v2");
  Api.default.setHeaders({ "x-company-id": "company1" });

  const personId = "person1";
  const client = new QueryClient();
  const { queryKey } = Api.people.getContactDetailsQueryOptions({ id: personId });
  const previous = { revision: 5, methods: [email, phone] };
  const reordered = [phone, email];
  client.setQueryData(queryKey, previous);

  let finishRequest: () => void = () => undefined;
  jest.mocked(axios.post).mockImplementation(
    () =>
      new Promise((resolve, reject) => {
        finishRequest = () => {
          if (success) resolve({ data: { revision: 6, methods: reordered } });
          else reject(new Error("Offline"));
        };
      }),
  );

  const wrapper = ({ children }: React.PropsWithChildren) => (
    <QueryClientProvider client={client}>{children}</QueryClientProvider>
  );
  const { result, unmount } = renderHook(() => useSaveProfileContactDetails(personId), {
    initialProps: undefined,
    wrapper,
  });
  const methods = reordered.map(({ id, type, label, value }) => ({ id, type, label, value }));
  const variables = { input: { revision: previous.revision, methods }, optimisticOrder: reordered };
  let saving = Promise.resolve(false);
  act(() => {
    saving = result.current.save(variables);
  });

  await waitFor(() => {
    expect(client.getQueryData(queryKey)).toEqual({ revision: 5, methods: reordered });
    expect(axios.post).toHaveBeenCalledTimes(1);
  });
  await act(async () => {
    expect(await result.current.save(variables)).toBe(false);
    finishRequest();
    expect(await saving).toBe(success);
  });

  expect(client.getQueryData(queryKey)).toEqual(success ? { revision: 6, methods: reordered } : previous);
  expect(axios.post).toHaveBeenCalledTimes(1);
  unmount();
  client.clear();
});

const email: ProfileContactMethod = {
  __typename: "contact_method",
  id: "method1",
  type: "email",
  label: "Work email",
  value: "alex@example.test",
  preferred: false,
  visibility: "company",
};

const phone: ProfileContactMethod = {
  __typename: "contact_method",
  id: "method2",
  type: "phone",
  label: "Phone",
  value: "+1 202 555 0100",
  preferred: false,
  visibility: "company",
};
