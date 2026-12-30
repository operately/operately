# Personal invitations

Invite members and outside collaborators from **Company Administration**. Each invitation reserves a place in that company. Access starts when the recipient accepts that company's invitation.

- With email delivery configured, Operately emails the link to the invited address. The inviter cannot copy it.
- Without email delivery, copy the link and send it privately to the intended person through a trusted channel.

A link expires after 24 hours. Renewing an invitation replaces the old link. Remove a pending person to cancel their invitation.

## Join a company

Open the private link, check the company and email address, and choose **Join Company**. Sign in with the invited account or switch accounts if prompted. If you are new, follow the prompts to create your account. Each company requires a separate invitation.

For terminal access, see [Join from the CLI](../cli/docs/authentication.md).

## Recover a manual account

If you set a password using a manually shared link, use that password to sign in. If you do not know it, contact the site administrator.

The site administrator must verify the person's identity and email address outside Operately before using [the manual recovery operation](../app/lib/operately/people/credentials.ex). It replaces the password, revokes prior sessions and credentials, and cancels pending email changes. Deliver the replacement password privately. The recipient still needs to accept each invitation.
