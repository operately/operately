import axios from "axios";
import Api from "@/api";
import { queryClient } from "@/api/queryClient";
import { QueryClient } from "@tanstack/react-query";
import { invalidateProjectCheckInQueries } from "./projectCheckInLifecycle";

jest.mock("axios");

describe("project check-in lifecycle queries", () => {
  beforeAll(() => {
    Api.default.setBasePath("/api/v2");
    Api.default.setHeaders({ "x-company-id": "company-1" });
  });

  it("loads the new project status on the next Work Map visit after a check-in", async () => {
    const input = { includeReviewer: true };
    const workMap = (status: string) => ({ data: { work_map: [{ id: "project-1", status }] } });
    jest.mocked(axios.get).mockResolvedValueOnce(workMap("on_track")).mockResolvedValueOnce(workMap("off_track"));
    try {
      expect((await Api.companies.getWorkMapQuery(input)).workMap[0]?.status).toBe("on_track");
      await invalidateProjectCheckInQueries(queryClient);
      expect((await Api.companies.getWorkMapQuery(input)).workMap[0]?.status).toBe("off_track");
    } finally {
      queryClient.clear();
    }
  });

  it("invalidates check-in detail, check-in list, and project detail queries", async () => {
    const queryClient = createQueryClient();
    const checkInKey = Api.projects.getCheckInQueryKey({ id: "check-in-1" });
    const listCheckInsKey = Api.projects.listCheckInsQueryKey({ projectId: "project-1" });
    const countKey = Api.projects.countChildrenQueryKey({ id: "project-1" });
    queryClient.setQueryData(countKey, {});
    const projectKey = Api.projects.getQueryKey({ id: "project-1" });
    const listProjectsKey = Api.projects.listQueryKey({});

    [checkInKey, listCheckInsKey, projectKey, listProjectsKey].forEach((queryKey) => {
      queryClient.setQueryData(queryKey, {});
    });

    await invalidateProjectCheckInQueries(queryClient);

    expect(queryClient.getQueryState(checkInKey)?.isInvalidated).toBe(true);
    expect(queryClient.getQueryState(listCheckInsKey)?.isInvalidated).toBe(true);
    expect(queryClient.getQueryState(countKey)?.isInvalidated).toBe(true);
    expect(queryClient.getQueryState(projectKey)?.isInvalidated).toBe(true);
    expect(queryClient.getQueryState(listProjectsKey)?.isInvalidated).toBe(false);
  });
});

function createQueryClient(): QueryClient {
  return new QueryClient({ defaultOptions: { queries: { retry: false } } });
}
