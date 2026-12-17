/** @jest-environment <rootDir>/../turboui/node_modules/jest-environment-jsdom */
import React from "react";
import axios from "axios";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import Api, { type WorkMapItem } from "@/api";
import { act, renderHook } from "@/__tests__/renderHook";
import { useWorkMapItems } from ".";

jest.mock("axios");
jest.mock("react-router", () => ({
  ...jest.requireActual("react-router"),
  useRouteLoaderData: () => ({ companyId: "acme" }),
}));

it("keeps concurrent children through a refresh and rolls back only the failed save", async () => {
  Api.default.setBasePath("/api/v2");
  const client = new QueryClient();
  const { result, rerender } = renderHook((items: WorkMapItem[]) => useWorkMapItems(items, { optimistic: true }), {
    initialProps: [],
    wrapper: ({ children }) => <QueryClientProvider client={client}>{children}</QueryClientProvider>,
  });

  const attrs = {
    space: { id: "general", name: "General", link: "/spaces/general" },
    accessLevels: { company: "edit", space: "edit" } as const,
  };
  const post = jest.mocked(axios.post);
  post.mockResolvedValueOnce({ data: { goal: { id: "launch-123" } } });
  await act(async () => {
    await result.current[1]({ ...attrs, type: "goal", name: "Launch", parentId: null });
  });
  const parent = result.current[0][0];
  if (!parent) throw new Error("Missing parent goal");

  const mapKey = Api.companies.getWorkMapQueryKey({ includeReviewer: true });
  client.setQueryData(mapKey, { workMap: [parent] });
  const goal = Promise.withResolvers<{ data: { goal: { id: string } } }>();
  const project = Promise.withResolvers<{ data: { project: { id: string } } }>();
  post.mockReturnValueOnce(goal.promise).mockReturnValueOnce(project.promise);
  const add = result.current[1];
  let first: ReturnType<typeof add>;
  let second: ReturnType<typeof add>;
  await act(async () => {
    first = add({ ...attrs, type: "goal", name: "Grow adoption", parentId: parent.id });
    second = add({ ...attrs, type: "project", name: "Pilot", parentId: parent.id });
  });

  const children = () => result.current[0][0]?.children;
  rerender([{ ...parent, name: "Updated launch" }]);
  expect(children()).toMatchObject([
    { name: "Grow adoption", isPending: true },
    { name: "Pilot", isPending: true },
  ]);

  await act(async () => {
    project.resolve({ data: { project: { id: "pilot-456" } } });
    await second;
  });
  // An early fetch could include the other row before its POST supplies an ID for deduplication.
  expect(client.getQueryState(mapKey)?.isInvalidated).toBe(false);
  rerender([{ ...parent, name: "Still refreshing" }]);
  const saved = children()?.[1];
  expect(saved).toMatchObject({
    id: "pilot-456",
    isPending: false,
    spacePath: "/acme/spaces/general/work-map",
    itemPath: expect.stringContaining("pilot-456"),
  });
  if (!saved) throw new Error("Missing saved project");
  rerender([{ ...parent, children: [{ ...saved, id: "456", progress: 20 }] }]);
  await act(async () => {
    goal.reject(new Error("Cannot save"));
    await expect(first).rejects.toThrow("Cannot save");
  });
  expect(client.getQueryState(mapKey)?.isInvalidated).toBe(true);
  expect(children()).toMatchObject([{ id: "456", progress: 20 }]);
  rerender([parent]);
  expect(children()).toEqual([]);
});
