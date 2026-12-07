import { useDeleteFeedActivity } from "@/models/activities/activityLifecycle";
import React from "react";
import { useTranslation } from "react-i18next";

import { Activity } from "@/api";
import type { CompanyQueryContext } from "@/models/companies/companyQueryContext";
import { PageModule } from "@/routes/types";

import { loader, useLoadedData } from "./loader";
import * as People from "@/models/people";

export default { name: "HomePage", loader, Page } as PageModule;

import { useMe } from "@/contexts/CurrentCompanyContext";
import { Feed, useFeedItemsQuery } from "@/features/Feed";
import { includesId, usePaths } from "@/routes/paths";
import { ContentListSkeleton, HomePage, showErrorToast } from "turboui";
import { Navigate } from "react-router";
import { canDeleteFeedItems } from "./feedPermissions";
import { shouldOpenCompanyWorkMap } from "./firstRun";
import { useHomePagePreloading } from "./useHomePagePreloading";

function Page() {
  const paths = usePaths();
  const me = useMe()!;
  const data = useLoadedData();
  const isOwner = includesId(data?.ownerIds ?? [], me.id);

  const openWorkMap = data
    ? shouldOpenCompanyWorkMap({
        isOwner,
        setupCompleted: data.company.setupCompleted,
        hasWorkItems: data.hasWorkItems,
      })
    : false;
  useHomePagePreloading({ spaces: data?.spaces ?? [], personId: me.id, enabled: !!data && !openWorkMap });

  if (!data) return <ContentListSkeleton />;

  const { company, spaces } = data;

  if (openWorkMap) {
    return <Navigate to={paths.workMapPath()} replace />;
  }

  const props: HomePage.Props = {
    firstName: People.firstName(me),
    spaces: spaces.map((space) => ({
      id: space.id!,
      name: space.name!,
      mission: space.mission,
      accessLevels: space.accessLevels,
      members: space.members ?? [],
      isCompanySpace: space.isCompanySpace,
      link: paths.spacePath(space.id!),
    })),
    canCreateSpace: company.permissions?.canCreateSpace || false,
    canInviteMembers: company.permissions?.canInviteMembers || false,
    newSpacePath: paths.newSpacePath(),
    invitePeoplePath: paths.invitePeoplePath(),
    activityFeed: (
      <ActivityFeed
        companyId={company.id}
        context={data.context}
        canDeleteItems={canDeleteFeedItems({ personId: me.id, adminIds: data.adminIds, ownerIds: data.ownerIds })}
      />
    ),
  };

  return <HomePage {...props} />;
}

function ActivityFeed({
  companyId,
  context,
  canDeleteItems,
}: {
  companyId: string;
  context: CompanyQueryContext;
  canDeleteItems: boolean;
}) {
  const { t } = useTranslation();
  const { data, loading, error, pagination } = useFeedItemsQuery("company", companyId, context);
  const { mutateAsync: deleteActivity } = useDeleteFeedActivity();

  const handleDeleteActivity = async (activity: Activity) => {
    if (!activity.id) return;

    try {
      await deleteActivity({ activityId: activity.id });
    } catch {
      showErrorToast(t("Could not delete feed item"), t("Please try again."));
    }
  };

  if (loading) return <ActivityFeedSkeleton />;
  if (error) return <div>{t("Error")}</div>;

  return (
    <Feed
      pagination={pagination}
      items={data?.activities ?? []}
      testId="company-feed"
      page="company"
      hideTopBorder
      paddedGroups
      canDeleteItems={canDeleteItems}
      onDeleteItem={handleDeleteActivity}
    />
  );
}

function ActivityFeedSkeleton() {
  return (
    <div className="w-full p-8">
      {/* Simulate 2 activity groups */}
      <ActivityGroupSkeleton />
      <ActivityGroupSkeleton />
    </div>
  );
}

function ActivityGroupSkeleton() {
  return (
    <div className="w-full border-t border-stroke-base animate-pulse flex flex-col sm:flex-row items-start gap-2 py-4">
      {/* Date section skeleton */}
      <div className="w-1/5 shrink-0 mb-2">
        <div className="h-4 bg-surface-dimmed rounded animate-pulse mb-1"></div>
        <div className="h-3 bg-surface-dimmed rounded animate-pulse w-3/4"></div>
      </div>

      {/* Activity items skeleton */}
      <div className="flex-1 flex flex-col gap-4">
        <ActivityItemSkeleton />
        <ActivityItemSkeleton />
        <ActivityItemSkeleton />
      </div>
    </div>
  );
}

function ActivityItemSkeleton() {
  return (
    <div className="flex flex-1 gap-3">
      {/* Avatar skeleton */}
      <div className="w-8 h-8 bg-surface-dimmed rounded-full animate-pulse"></div>

      {/* Content skeleton */}
      <div className="w-full break-words -mt-0.5">
        <div className="h-4 bg-surface-dimmed rounded animate-pulse mb-1 w-3/4"></div>
        <div className="h-3 bg-surface-dimmed rounded animate-pulse w-1/2"></div>
      </div>
    </div>
  );
}
