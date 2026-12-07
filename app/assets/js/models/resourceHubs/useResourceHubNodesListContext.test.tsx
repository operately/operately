/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React from "react";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { showErrorToast } from "turboui";
import { act, renderHook, waitFor } from "@/__tests__/renderHook";
import { useResourceHubNodesListContext, type NodesProps } from "./useResourceHubNodesListContext";

jest.mock("react-router", () => ({ useNavigate: () => jest.fn() }));
jest.mock("@/routes/paths", () => ({
  compareIds: jest.fn(),
  usePaths: () => ({ resourceHubFolderPath: (id: string) => `/folders/${id}` }),
}));
jest.mock("@/models/subscriptions", () => ({
  useSubscriptionsAdapter: () => ({ currentSubscribersList: [] }),
}));
jest.mock("./resourceHubLifecycle", () => ({
  useDeleteDocument: () => ({ mutateAsync: jest.fn() }),
  useDeleteFile: () => ({ mutateAsync: jest.fn() }),
  useDeleteFolder: () => ({ mutateAsync: jest.fn() }),
  useDeleteLink: () => ({ mutateAsync: jest.fn() }),
  useRenameFolder: () => ({ mutateAsync: jest.fn() }),
  useMoveResource: () => ({ mutateAsync: jest.fn() }),
  useCreateDocument: () => ({ mutateAsync: jest.fn() }),
  useCopyFolder: () => ({ mutateAsync: jest.fn() }),
}));
jest.mock("turboui", () => ({ showErrorToast: jest.fn(), sortNodesWithFoldersFirst: jest.fn() }));

const folderProps: NodesProps = {
  type: "folder",
  folder: {
    __typename: "resource_hub_folder",
    id: "folder-1",
    name: "Files",
    resourceHubId: "hub-1",
    permissions: { __typename: "resource_hub_permissions", canView: true },
    potentialSubscribers: [],
  },
  nodes: [],
  refetch: jest.fn(),
};

it("handles a failed folder download and lets the user select Download again", async () => {
  const client = new QueryClient();
  const fetchMock = jest
    .fn()
    .mockRejectedValueOnce(new TypeError("Failed to fetch"))
    .mockResolvedValueOnce({
      ok: true,
      blob: async () => new Blob(["file"]),
    });
  const originalFetch = global.fetch;
  global.fetch = fetchMock;
  const originalCreateObjectURL = URL.createObjectURL;
  const originalRevokeObjectURL = URL.revokeObjectURL;
  URL.createObjectURL = jest.fn().mockReturnValue("blob:test");
  URL.revokeObjectURL = jest.fn();
  const click = jest.spyOn(HTMLAnchorElement.prototype, "click").mockImplementation(() => {});

  try {
    const { result } = renderHook(() => useResourceHubNodesListContext(folderProps), {
      initialProps: undefined,
      wrapper: ({ children }) => <QueryClientProvider client={client}>{children}</QueryClientProvider>,
    });

    await act(async () => result.current.actions.downloadFile?.("/blobs/file-1", "report.pdf"));
    await waitFor(() => expect(showErrorToast).toHaveBeenCalledTimes(1));
    expect(click).not.toHaveBeenCalled();

    await act(async () => result.current.actions.downloadFile?.("/blobs/file-1", "report.pdf"));
    await waitFor(() => expect(click).toHaveBeenCalledTimes(1));
    expect(showErrorToast).toHaveBeenCalledTimes(1);
    expect(URL.revokeObjectURL).toHaveBeenCalledWith("blob:test");
  } finally {
    global.fetch = originalFetch;
    URL.createObjectURL = originalCreateObjectURL;
    URL.revokeObjectURL = originalRevokeObjectURL;
    click.mockRestore();
    client.clear();
  }
});
