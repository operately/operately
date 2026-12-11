import React from "react";
import { useQuery } from "@tanstack/react-query";

import Api from "@/api";
import { ProfileContactDetails } from "turboui";
import { useSaveProfileContactDetails } from "./profileContactDetailsLifecycle";

interface Props {
  personId: string;
  canEdit: boolean;
  compact?: boolean;
  notice?: React.ReactNode;
}

export function ProfileContactDetailsSection({ personId, canEdit, compact, notice }: Props) {
  const mutation = useSaveProfileContactDetails(personId);
  const details = useQuery({
    ...Api.people.getContactDetailsQueryOptions({ id: personId }),
    gcTime: 0,
    refetchOnWindowFocus: !mutation.isPending,
    refetchOnReconnect: !mutation.isPending,
  });

  const revision = details.data?.revision;
  const methods = details.isError ? [] : (details.data?.methods ?? []);
  const profileMethods = methods.filter(
    (method) => method.visibility !== "selected_people" || method.viewerIds?.length,
  );

  return (
    <ProfileContactDetails
      key={personId}
      methods={canEdit ? methods : profileMethods}
      loading={details.isPending}
      failed={details.isError}
      busy={mutation.isPending}
      compact={compact}
      notice={notice}
      onSave={
        canEdit && !details.isError && revision != null
          ? (methods, options) =>
              mutation.save({ input: { revision, methods }, optimisticOrder: options?.optimisticOrder })
          : undefined
      }
    />
  );
}
