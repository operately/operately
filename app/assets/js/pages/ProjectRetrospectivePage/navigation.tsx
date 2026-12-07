import i18n from "@/i18n";
import type { Project, Space } from "@/api";
import type { Paths } from "@/routes/paths";

type NavigationProject = Pick<Project, "id" | "name"> & { space?: Pick<Space, "id" | "name"> | null };

export function buildProjectRetrospectiveNavigation(project: NavigationProject, paths: Paths) {
  const items: { to: string; label: string }[] = [];

  if (project.space) {
    items.push({ to: paths.spacePath(project.space.id), label: project.space.name });
    items.push({ to: paths.spaceWorkMapPath(project.space.id, "projects"), label: i18n.t("Work Map") });
  } else {
    items.push({ to: paths.workMapPath("projects"), label: i18n.t("Work Map") });
  }

  items.push({ to: paths.projectPath(project.id), label: project.name });
  return items;
}

export function buildProjectRetrospectiveEditNavigation(project: NavigationProject, paths: Paths) {
  return [
    ...buildProjectRetrospectiveNavigation(project, paths),
    { to: paths.projectRetrospectivePath(project.id), label: i18n.t("Retrospective") },
  ];
}
