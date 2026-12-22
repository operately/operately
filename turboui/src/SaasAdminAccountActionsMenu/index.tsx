import React from "react";
import { useTranslation } from "react-i18next";
import { IconCopy, IconShieldLock, IconShieldSearch, IconTrash } from "../icons";
import { Menu, MenuActionItem } from "../Menu";

interface SaasAdminAccountActionsMenuProps {
  account: { id: string; siteAdmin: boolean; restriction?: string | null };
  onAccess: () => void;
  onCopyId: () => void;
  onPromote: () => void;
  onDemote: () => void;
  onDelete: () => void;
}

export function SaasAdminAccountActionsMenu({
  account,
  onAccess,
  onCopyId,
  onPromote,
  onDemote,
  onDelete,
}: SaasAdminAccountActionsMenuProps) {
  const { t } = useTranslation();
  const canPromote = !account.siteAdmin && (!account.restriction || account.restriction === "none");

  return (
    <Menu align="end" testId={`account-actions-${account.id}`}>
      <MenuActionItem icon={IconCopy} onClick={onCopyId} testId={`copy-account-id-${account.id}`}>
        {t("Copy account ID")}
      </MenuActionItem>
      <MenuActionItem icon={IconShieldSearch} onClick={onAccess} testId={`account-access-${account.id}`}>
        {t("Review restrictions")}
      </MenuActionItem>
      {canPromote && (
        <MenuActionItem icon={IconShieldLock} onClick={onPromote} testId={`promote-account-${account.id}`}>
          {t("Promote to site admin")}
        </MenuActionItem>
      )}
      {account.siteAdmin && (
        <MenuActionItem icon={IconShieldLock} danger onClick={onDemote} testId={`demote-account-${account.id}`}>
          {t("Remove site admin access")}
        </MenuActionItem>
      )}
      <MenuActionItem icon={IconTrash} danger onClick={onDelete} testId={`delete-account-${account.id}`}>
        {t("Delete account")}
      </MenuActionItem>
    </Menu>
  );
}
