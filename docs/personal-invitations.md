# Personal invitations

Invite members and outside collaborators from **Company Administration**. An invitation reserves a seat. Access starts when the recipient accepts.

- **Email configured.** Operately emails the private link directly to the recipient. The inviter cannot copy it.
- **No email configured.** The inviter copies the link and shares it privately with the recipient through a trusted channel.

Links expire after 24 hours. Renewing an invitation replaces the link. Removing a pending person cancels the invitation.

## Join a company

Open the link and check the company and email address. Sign in to the matching account or create one if prompted. Choose **Join Company**. Repeat for each company.

You can also [join from the CLI](../cli/docs/authentication.md#join-company).

## Recover a manual account

If you set a password through a manual link, use it to sign in. If you don’t know it, contact your site administrator.

The site administrator must verify your identity and email address outside Operately before [resetting access](../app/lib/operately/people/credentials.ex). Recovery replaces the password, revokes sessions and credentials, and cancels pending email changes. The administrator must share the replacement password privately. You still need to accept each invitation.

## Security guarantees

Companies on the same installation share accounts. Suppose Bob uses a manual link to register an account with Alice’s email. If another company automatically adds that account when it invites Alice, Bob gains access.

1. **Keep invitations private.** An email match alone must never reveal an invitation or grant access.
2. **Require explicit acceptance.** Opening a link or signing in grants no membership. Joining one company leaves other invitations pending.
3. **Protect existing accounts.** Require sign-in even if the account has never been used. An invitation must never set or replace its password.
4. **Keep delivery methods distinct.** Never show an emailed link to the inviter. A manual link cannot prove mailbox ownership because the inviter also knows the link.
5. **Protect accounts created with a password through a manual link.** If Alice joined through Google, Bob could still sign in with the password he set. Require the password and block Google sign-in, email codes and self-service password resets until site-admin recovery.

See the [acceptance tests](../app/test/operately/operations/accept_personal_invitation_test.exs) for both invitation orders and account recovery.
