import type { InviteLink } from "@/api";
import * as Invitations from "@/models/invitations";
import { isInvalidInviteLinkDomainsError } from "@/models/invitations/inviteLinkDomainError";
import React from "react";
import { useTranslation } from "react-i18next";

import { loader, useLoadedData } from "./loader";
import { PageModule } from "@/routes/types";
import { InvitePeoplePage, showErrorToast } from "turboui";
import { usePaths } from "../../routes/paths";
import { useCompanyLoaderData } from "@/routes/useCompanyLoaderData";

export default { name: "InviteTeamPage", loader, Page } as PageModule;

interface DomainState {
  enabled: boolean;
  value: string;
  error: string | null;
}

function Page() {
  const { link } = useLoadedData();

  return <InviteTeam key={link.id ?? link.token} link={link} />;
}

function InviteTeam({ link }: { link: InviteLink }) {
  const { t } = useTranslation();
  const paths = usePaths();
  const data = useCompanyLoaderData();
  const company = data?.company;
  const navigationItems = React.useMemo(
    () => [
      { to: paths.companyAdminPath(), label: t("Company Administration") },
      { to: paths.companyManagePeoplePath(), label: t("Manage Team Members") },
    ],
    [paths, t],
  );

  const { mutateAsync: updateLink } = Invitations.useUpdateCompanyInviteLink();
  const { mutateAsync: resetLink, isPending: resettingLink } = Invitations.useResetCompanyInviteLink();
  const invitationUrl = `${window.location.origin}/join/${link.token}`;
  const [linkEnabled, setLinkEnabled] = React.useState(link.isActive ?? false);
  const [pageError, setPageError] = React.useState<string | null>(null);

  const allowedDomains = link.allowedDomains?.join(", ") ?? "";
  const [domainDraft, setDomainDraft] = React.useState<DomainState | null>(null);
  const pendingDomainSave = React.useRef<DomainState | null>(null);
  const domainState = domainDraft ?? {
    enabled: allowedDomains.length > 0,
    value: allowedDomains,
    error: null,
  };

  React.useEffect(() => {
    setLinkEnabled(link.isActive ?? false);
  }, [link.isActive]);

  const saveDomainRestrictions = async (draft: DomainState) => {
    const pending = pendingDomainSave.current;
    if (pending?.enabled === draft.enabled && pending.value === draft.value) return;
    const previousDraft = pending ? null : domainDraft;
    pendingDomainSave.current = draft;
    setDomainDraft(draft);

    const submittedDomains = draft.enabled
      ? draft.value
          .split(",")
          .map((domain) => domain.trim())
          .filter(Boolean)
      : [];

    try {
      await updateLink({ allowedDomains: submittedDomains });
      if (pendingDomainSave.current !== draft) return;
      const openedEmptyField = draft.enabled && !allowedDomains && submittedDomains.length === 0;
      setDomainDraft(openedEmptyField ? { enabled: true, value: "", error: null } : null);
    } catch (error) {
      const message = isInvalidInviteLinkDomainsError(error) ? error.response?.data?.message : undefined;
      if (!message) showErrorToast(t("Network Error"), t("Failed to update trusted domains"));
      if (pendingDomainSave.current === draft) {
        setDomainDraft(message ? { ...draft, error: message } : previousDraft);
      }
    } finally {
      if (pendingDomainSave.current === draft) pendingDomainSave.current = null;
    }
  };

  const handleDomainToggle = (enabled: boolean) => {
    return saveDomainRestrictions({ enabled, value: enabled ? allowedDomains : "", error: null });
  };

  const handleDomainChange = (value: string) => {
    if (!domainState.enabled || value === domainState.value) return;
    return saveDomainRestrictions({ ...domainState, value });
  };

  const handleToggleLink = async () => {
    const oldValue = linkEnabled;
    const newValue = !linkEnabled;

    try {
      setLinkEnabled(newValue);
      await updateLink({ isActive: newValue });
    } catch (error) {
      showErrorToast(t("Network Error"), t("Failed to disable invite link."));
      setLinkEnabled(oldValue);
    }
  };

  const handleResetLink = async () => {
    setPageError(null);

    try {
      await resetLink({});
    } catch (error) {
      showErrorToast(t("Network Error"), t("Failed to reset invite link."));
      setPageError(t("Failed to reset invite link. Please try again."));
    }
  };

  const domainRestriction = React.useMemo(() => {
    return {
      enabled: domainState.enabled,
      value: domainState.value,
      onToggle: handleDomainToggle,
      onChange: handleDomainChange,
      error: domainState.error ?? undefined,
    };
  }, [domainState.enabled, domainState.value, domainState.error, handleDomainToggle, handleDomainChange]);

  return (
    <InvitePeoplePage
      companyName={company?.name || ""}
      navigationItems={navigationItems}
      invitationLink={invitationUrl}
      onToggleLink={handleToggleLink}
      linkEnabled={linkEnabled}
      onResetLink={handleResetLink}
      isResettingLink={resettingLink}
      domainRestriction={domainRestriction}
      inviteIndividuallyHref={paths.companyManagePeopleAddPeoplePath()}
      testId="invite-team-page"
      errorMessage={pageError ?? undefined}
    />
  );
}
