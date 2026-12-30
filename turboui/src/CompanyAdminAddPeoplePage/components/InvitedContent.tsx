import React from "react";
import { useTranslation } from "react-i18next";
import { InviteLinkPanel } from "./InviteLinkPanel";
import { ResourceAccessContent, ResourceAccessContentProps } from "./ResourceAccessContent";

interface Props extends ResourceAccessContentProps {
  fullName: string;
  companyName: string;
  inviteLink: string | null;
  isGuest: boolean;
}

export function InvitedContent(props: Props) {
  const { t } = useTranslation();

  return (
    <div data-test-id="invitation-issued">
      <div className="text-content-accent text-xl sm:text-2xl font-bold leading-tight">
        {props.inviteLink
          ? t("Share this URL with {{name}} to invite them to the company:", { name: props.fullName })
          : t("{{name}} has been invited by email", { name: props.fullName })}
      </div>

      {props.inviteLink && (
        <InviteLinkPanel
          link={props.inviteLink}
          invitationMessage={t(
            "Hi {{name}}, I've invited you to join {{company}} on Operately. Accept your invitation here: {{link}}",
            { name: props.fullName, company: props.companyName, link: props.inviteLink },
          )}
          footer={t("The link will expire in 24 hours for security reasons.")}
        />
      )}

      {props.isGuest && <ResourceAccessContent {...props} />}
    </div>
  );
}
