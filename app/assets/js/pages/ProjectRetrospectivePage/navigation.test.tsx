import type { Project, Space } from "@/api";
import type { Paths } from "@/routes/paths";
import { buildProjectRetrospectiveEditNavigation, buildProjectRetrospectiveNavigation } from "./navigation";

const paths = {
  spacePath: (id: string) => `/spaces/${id}`,
  spaceWorkMapPath: (id: string, tab: string) => `/spaces/${id}/work-map?tab=${tab}`,
  workMapPath: (tab: string) => `/work-map?tab=${tab}`,
  projectPath: (id: string) => `/projects/${id}`,
  projectRetrospectivePath: (id: string) => `/projects/${id}/retrospective`,
} as Paths;

type NavigationProject = Pick<Project, "id" | "name"> & { space?: Pick<Space, "id" | "name"> | null };

const project: NavigationProject = {
  id: "project-1",
  name: "Apollo",
  space: { id: "space-1", name: "Operations" },
};

describe("project retrospective navigation", () => {
  it("links the view page to the space, its project work map, and the project", () => {
    expect(buildProjectRetrospectiveNavigation(project, paths)).toEqual([
      { to: "/spaces/space-1", label: "Operations" },
      { to: "/spaces/space-1/work-map?tab=projects", label: "Work Map" },
      { to: "/projects/project-1", label: "Apollo" },
    ]);
  });

  it("adds a retrospective link on the edit page", () => {
    expect(buildProjectRetrospectiveEditNavigation(project, paths)).toEqual([
      { to: "/spaces/space-1", label: "Operations" },
      { to: "/spaces/space-1/work-map?tab=projects", label: "Work Map" },
      { to: "/projects/project-1", label: "Apollo" },
      { to: "/projects/project-1/retrospective", label: "Retrospective" },
    ]);
  });

  it("uses the company work map when the space is inaccessible", () => {
    const projectWithoutSpace: NavigationProject = { id: "project-1", name: "Apollo", space: null };

    expect(buildProjectRetrospectiveNavigation(projectWithoutSpace, paths)).toEqual([
      { to: "/work-map?tab=projects", label: "Work Map" },
      { to: "/projects/project-1", label: "Apollo" },
    ]);
    expect(buildProjectRetrospectiveEditNavigation(projectWithoutSpace, paths)).toEqual([
      { to: "/work-map?tab=projects", label: "Work Map" },
      { to: "/projects/project-1", label: "Apollo" },
      { to: "/projects/project-1/retrospective", label: "Retrospective" },
    ]);
  });
});
