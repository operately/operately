import { PageModule } from "@/routes/types";

import { loader, useLoadedData } from "./loader";
import * as Companies from "@/models/companies";
import * as Permissions from "@/models/permissions";
import * as People from "@/models/people";
import * as Time from "@/utils/time";
import * as React from "react";
import { useTranslation } from "react-i18next";
import type { TFunction } from "i18next";

import { useMe } from "@/contexts/CurrentCompanyContext";
import { PermissionLevels } from "@/features/Permissions/PermissionLevels";
import { tn } from "@/i18n";
import { usePaths } from "@/routes/paths";
import axios from "axios";
import { CompanyAdminManagePeoplePage, showErrorToast } from "turboui";

export default { name: "CompanyAdminManagePeoplePage", loader, Page } as PageModule;

function Page() {
  const { t } = useTranslation();
  const { company, invitedPeople, currentMembers, guests } = useLoadedData();
  const paths = usePaths();
  const myId = useMe()?.id;
  const isOwner = currentMembers.some(
    (person) => person.id === myId && person.accessLevel === PermissionLevels.FULL_ACCESS,
  );
  const { mutateAsync: remove } = Companies.useRemoveCompanyMember();
  const { mutateAsync: createInvite } = Companies.useNewInvitationToken();
  const { mutateAsync: convertToGuest } = Companies.useConvertMemberToGuest();
  const { mutateAsync: editPermissions } = Companies.useUpdateMembersPermissions();

  const buildPerson = React.useCallback(
    (person: People.Person): CompanyAdminManagePeoplePage.Person => {
      const hasValidInvite = People.hasValidInvite(person);
      const invitationExpired = People.hasInvitationExpired(person);
      const inviteToken = person.inviteLink?.token;

      return {
        id: person.id!,
        fullName: person.fullName || "",
        title: person.title || "",
        email: person.email,
        avatarUrl: person.avatarUrl || null,
        hasOpenInvitation: !!person.hasOpenInvitation,
        hasValidInvite,
        invitationExpired,
        expiresIn: hasValidInvite ? buildExpiresIn(person.inviteLink || null, t) : null,
        profilePath: paths.profilePath(person.id!),
        profileEditPath: paths.profileEditPath(person.id!, { from: "admin-manage-people" }),
        inviteLinkUrl: inviteToken ? Companies.createInvitationUrl(inviteToken) : null,
        canRemove: !!myId && myId !== person.id,
        accessLevel: person.accessLevel || undefined,
      };
    },
    [myId, paths, t],
  );

  const invited = React.useMemo(() => invitedPeople.map(buildPerson), [invitedPeople, buildPerson]);
  const members = React.useMemo(() => currentMembers.map(buildPerson), [currentMembers, buildPerson]);
  const collaborators = React.useMemo(() => guests.map(buildPerson), [guests, buildPerson]);

  const handleRemove = React.useCallback(
    async (personId: string) => {
      await remove({ personId });
    },
    [remove],
  );

  const handleConvertToGuest = React.useCallback(
    async (personId: string) => {
      await convertToGuest({ personId });
    },
    [convertToGuest],
  );

  const handleCreateInvite = React.useCallback(
    async (personId: string) => {
      try {
        const res = await createInvite({ personId });
        const token = res.inviteLink.token;
        return token ? Companies.createInvitationUrl(token) : null;
      } catch (error) {
        const rateLimited = axios.isAxiosError(error) && error.response?.status === 429;
        showErrorToast(
          t("Error"),
          rateLimited ? t("Too many requests. Try again in a minute.") : t("Something went wrong. Please try again."),
        );
        throw error;
      }
    },
    [createInvite, t],
  );

  const handleChangeAccessLevel = React.useCallback(
    async (personId: string, accessLevel: Permissions.AccessOptions) => {
      await editPermissions({ members: [{ id: personId, accessLevel }] });
    },
    [editPermissions],
  );

  const navigationItems = React.useMemo(
    () => [{ to: paths.companyAdminPath(), label: t("Company Administration") }],
    [paths, t],
  );

  return (
    <CompanyAdminManagePeoplePage
      companyName={company?.name || ""}
      navigationItems={navigationItems}
      addMemberPath={paths.invitePeoplePath()}
      invitedPeople={invited}
      currentMembers={members}
      outsideCollaborators={collaborators}
      onRemovePerson={handleRemove}
      onConvertToGuest={handleConvertToGuest}
      onReissueInvitation={handleCreateInvite}
      onRenewInvitation={handleCreateInvite}
      onChangeAccessLevel={handleChangeAccessLevel}
      testId="manage-people-page"
      permissions={{ ...company.permissions, isOwner }}
    />
  );
}

function buildExpiresIn(inviteLink: People.InviteLink | null, t: TFunction): string | null {
  if (!inviteLink?.expiresAt) return null;

  const expiresAt = Time.parse(inviteLink.expiresAt);
  if (!expiresAt) return null;

  const diff = +expiresAt - +new Date();
  if (diff < 0) return null;

  if (diff < 60 * 1000) {
    return t("less than a minute");
  }

  if (diff < 60 * 60 * 1000) {
    const value = Math.ceil(diff / (60 * 1000));
    return tn("1 minute", "{{count}} minutes", value);
  }

  if (diff < 24 * 60 * 60 * 1000) {
    const value = Math.ceil(diff / (60 * 60 * 1000));
    return tn("1 hour", "{{count}} hours", value);
  }

  const value = Math.ceil(diff / (24 * 60 * 60 * 1000));
  return tn("1 day", "{{count}} days", value);
}
