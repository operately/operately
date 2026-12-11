import { useTaskList } from "@/models/richContent/taskListLifecycle";
import { useRichEditorHandlers } from "@/hooks/useRichEditorHandlers";
import React from "react";
import { useTranslation } from "react-i18next";

import * as People from "@/models/people";
import * as Tasks from "@/models/tasks";

import { Feed, useFeedItemsQuery } from "@/features/Feed";
import { PageModule } from "@/routes/types";
import { assertPresentOr404 } from "@/utils/assertions";
import { ProfilePage, WorkMap } from "turboui";

import { ProfileContactDetailsSection } from "@/models/people/ProfileContactDetailsSection";
import { ProfileTaskSlideIn } from "./ProfileTaskSlideIn";
import { loader, useLoadedData } from "./loader";

import { compareIds, usePaths } from "@/routes/paths";
import { convertToWorkMapItems } from "../../models/workMap";
import { useMe } from "@/contexts/CurrentCompanyContext";
import { useWorkMapV2Enabled } from "@/hooks/useWorkMapV2Enabled";
import { useFormattedTimePreferences } from "@/hooks/useFormattedTimePreferences";

export default { name: "ProfilePage", loader, Page } as PageModule;

function Page() {
  const { t } = useTranslation();
  const paths = usePaths();
  const me = useMe();
  const { mentionedPersonLookup } = useRichEditorHandlers();
  const showKpiTargets = useWorkMapV2Enabled();
  const formattedTimePreferences = useFormattedTimePreferences();
  const { person, workMap, reviewerWorkMap, taskOrdering } = useLoadedData();
  const taskOrderingMutation = People.useUpdateTaskOrdering();
  const updateTaskStatus = Tasks.useUpdateTaskStatus();

  const onTaskStatusChange: WorkMap.TaskStatusChangeFn = async (task, status) => {
    await updateTaskStatus.mutateAsync({
      taskId: task.id,
      type: task.project ? "project" : "space",
      status: Tasks.serializeTaskStatus(status),
    });
  };

  const isOwnProfile = compareIds(me?.id, person.id);
  const taskList = useTaskList({
    resourceType: "person",
    resourceId: person.id,
    field: "description",
    canEdit: compareIds(me?.id, person.id) && canEditProfile(person),
  });

  const parsedPerson = People.parsePersonForTurboUi(paths, person);
  const viewer = People.parsePersonForTurboUi(paths, me) || null;
  const manager = People.parsePersonForTurboUi(paths, person.manager);

  assertPresentOr404(parsedPerson);

  const props: ProfilePage.Props = {
    title: [person.fullName, t("Profile")],

    viewer,
    person: parsedPerson,
    peers: People.parsePeopleForTurboUi(paths, People.sortByName(person.peers || [])),
    reports: People.parsePeopleForTurboUi(paths, People.sortByName(person.reports || [])),
    manager,

    workMap: convertToWorkMapItems(paths, workMap, [], showKpiTargets),
    reviewerWorkMap: convertToWorkMapItems(paths, reviewerWorkMap, [], showKpiTargets),
    taskOrdering: isOwnProfile ? taskOrdering : [],
    onTaskOrderingChange: taskOrderingMutation.save,
    taskOrderingSaving: taskOrderingMutation.isPending,
    onTaskStatusChange,
    renderTaskSlideIn: (taskId, close, parent) => (
      <ProfileTaskSlideIn key={taskId} taskId={taskId} close={close} parent={parent} />
    ),

    canEditProfile: canEditProfile(person),
    editProfilePath: paths.profileEditPath(person.id),

    activityFeed: <ActivityFeed personId={person.id} />,
    aboutMe: person.description,
    contactDetails: <ProfileContactDetailsSection key={person.id} personId={person.id} canEdit={false} />,
    mentionedPersonLookup,
    taskList,
    formattedTimePreferences,
  };

  return <ProfilePage {...props} />;
}

function ActivityFeed({ personId }: { personId: string }) {
  const { t } = useTranslation();
  const { data, loading, error, pagination } = useFeedItemsQuery("person", personId);

  if (loading) return <div>{t("Loading...")}</div>;
  if (error) return <div>{t("Error")}</div>;

  return <Feed pagination={pagination} items={data?.activities || []} testId="profile-feed" page="profile" />;
}

function canEditProfile(person: People.Person) {
  return person.permissions?.canEditProfile ?? false;
}
