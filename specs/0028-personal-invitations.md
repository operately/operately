# Personal invitations

Follow the [security guarantees](../docs/personal-invitations.md#security-guarantees) on the web, in the CLI and through the API. These rules apply to new personal invitations. Keep existing accounts and memberships. Let outstanding links expire normally.

## Issue an invitation

- [Reserve the seat](../app/lib/operately/operations/invite_person.ex) and create the person and invitation in one transaction. Keep roles and assignments, but leave `people.account_id` empty until acceptance. Suppress ordinary notifications and digests.
- Allow one pending invitation per company and normalized email. Bind it to the person and, if present, the existing account ID. A company-wide link cannot claim a pending role.
- [Record the delivery method](../app/lib/operately/invite_links/invitation_delivery.ex) on each token. The form uses cached settings for guidance. Check current settings when issuing or renewing a link. Never fall back to manual delivery on error. Keep tokens out of logs and feeds.
- [Expire the link](../app/lib/operately/invite_links/personal_invitation.ex) after 24 hours. Keep the reservation until acceptance or cancellation. Rate-limit resends and replace the token each time. Cancellation removes the pending person unless they were imported or restored. Suspend those people to preserve their work.
- During imports, link only the importer. Queue invitations for other eligible people in the import transaction. Send emails after commit.

## Accept an invitation

Show the company and invited address. Allow invited users to join even when public signup is disabled.

[Accept in one transaction](../app/lib/operately/operations/accept_personal_invitation.ex). Lock the matching account first, then the invitation and person. Recheck the token, expiry, company, recipient and access restrictions. Link only that person, consume only that invitation and record one join. Issue sessions after commit.

For new accounts, confirm the email only through an emailed invitation or a matching verified Google identity. Manual password setup sets `password_only` and leaves `confirmed_at` empty. Older accounts can also lack `confirmed_at`, so check `password_only` directly.

## Regression tests

- [Invitation lifecycle](../app/test/operately/invite_links/personal_invitation_test.exs) covers independent invitations, expiry, renewal and cancellation.
- [Acceptance](../app/test/operately/operations/accept_personal_invitation_test.exs) covers both invitation orders, wrong accounts, stale links, concurrent joins and rollback.
- [Recovery](../app/test/operately/people/credentials_test.exs) verifies that prior credentials stop working. The recipient must still accept each invitation.

## Implementation history

[Lifecycle #6264](https://github.com/operately/operately/pull/6264) · [Acceptance #6268](https://github.com/operately/operately/pull/6268) · [Delivery and imports #6274](https://github.com/operately/operately/pull/6274) · [Client integration and rollout #6276](https://github.com/operately/operately/pull/6276)
