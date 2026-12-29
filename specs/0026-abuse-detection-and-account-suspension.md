# Abuse detection and account suspension

Detect automated abuse across Operately, restrict the account responsible, and optionally notify recipients by email. A single account must have the same restrictions across all companies, sessions, and API tokens.

In the December 21 incident, one account made 343 requests in a minute. Of those, 305 returned 400 or 404 across 305 distinct paths. The account also attempted to start an administrator support session and triggered the internal network protection on OAuth client metadata requests. The rules below should interrupt a similar incident during the first burst.

## Shared rate limiter

Use one [shared rate limiter](../app/lib/operately/rate_limit.ex) for MCP and request monitoring. Reuse the supervised ETS table, configurable fixed windows, and expiry cleanup. Keep separate counters for each rule. The [MCP module](../app/lib/operately/mcp/rate_limit.ex) owns its existing settings so disabling MCP limits does not disable other rules.

1. **Before authentication, per IP.** In `OperatelyWeb.Endpoint`, check the client IP before parsing request bodies on API, admin API, sign-in, OAuth, and MCP routes. This covers anonymous and authenticated traffic. Use the peer address unless a trusted proxy supplies the client address. Skip static assets, health checks, webhooks, and sign-out. By default, allow 1,200 requests per IP per minute per instance. Return HTTP 429 with `Retry-After` until the window ends. An IP limit never creates an account incident.
2. **After authentication, per account.** Run the same plug once `current_account` is available in each pipeline. Count each incoming request once per account across web, CLI, external API, MCP, authenticated OAuth, and admin routes. All companies, sessions, tokens, and grants for that account share the counter on that instance. Attribute support sessions to the acting administrator. Skip anonymous requests, sign-out, and requests already blocked by an active restriction.

Preserve the existing MCP tool limits per grant, OAuth limits per IP and client, and client metadata fetch limits per client. Keep their current thresholds and response formats. Leave signup limits unchanged.

Each application instance counts independently. Traffic split across instances can reach a higher total, and a restart clears local counters. Bound the distinct-path sets and prune expired entries. Store account restrictions, suspensions, bans, and incident history in PostgreSQL so decisions apply across instances and survive restarts. The first version requires no Redis or distributed counter service.

## Account detection rules

Use configurable thresholds. Apply the strongest matching action. A weaker rule or a retry must never shorten or extend an existing restriction.

| Signal | Default | Action |
| --- | --- | --- |
| High request volume | More than 300 requests in 60 seconds | Throttle for 5 minutes |
| Many distinct failed requests | 400 or 404 responses on 50 distinct API paths in 60 seconds | Restrict for 1 hour |
| Denied administrator access | 3 authorization denials on site-admin operations in 5 minutes, including support session creation | Flag for investigation |
| Blocked internal network access | 2 confirmed internal network blocks during OAuth client metadata fetches in 5 minutes | Suspend for 24 hours |
| Multiple independent signals | Any 2 of distinct API failures, denied administrator access, and blocked internal network access within 1 hour | Suspend until a site administrator reviews the incident |
| Repeated confirmed abuse | A site administrator confirms a second distinct incident for the same account | Automatically ban the account permanently |

Check account volume before dispatch. Record distinct failures when the response status is known on authenticated API requests. Exclude browser cookie requests identified as embedded resources, navigations or cross-site loads. Paths outside the authenticated pipelines do not contribute to account restrictions. The endpoint IP limit still applies to covered prefixes. Ignore query strings and normalize resource IDs so repeated failures on one operation count once. Count only explicit internal network denials from the metadata validator. Exclude ordinary fetch failures and requests that cannot be reliably attributed to the account, such as an unsolicited OAuth link opened in a browser.

Volume alone never contributes to a review suspension. Group signals for one account within an hour of the first signal into one incident. Record each threshold crossing once and keep aggregate counts. An administrator can confirm each incident only once.

## Enforcement

- **Throttle and restriction.** Return HTTP 429 with `Retry-After` on covered requests until the deadline. Keep credentials intact and allow sign-out. Expiry restores access automatically.
- **Suspension and ban.** Block sign-in, company creation, authenticated requests, and credential issuance or refresh. Invalidate web, desktop, mobile, and CLI sessions, pending sign-in approvals, API tokens for every membership, OAuth authorization codes, MCP grants, tokens, and sessions. Disconnect open sockets and reject old socket credentials.
- **Preservation.** Store enforcement on the account. Preserve companies, ownership, membership status, content, and evidence. Do not run `AccountDeleting` or change `Person.suspended`. Other accounts in the same companies keep their existing access.
- **Restoration.** A timed suspension expires automatically. A review suspension lasts until a site administrator releases it. A permanent ban has no expiry. Restoring access requires a fresh sign-in and never reactivates revoked credentials or clears independently suspended memberships.

## Administrator workflow

Extend the site admin Accounts screen with the current action, expiry, reason, and incident history. Let site administrators suspend an account, confirm abuse, dismiss an incident, or restore access. Require a reason for manual actions. Record the actor, time, evidence, and outcome. Dismissing an incident lifts only the restrictions it caused.

## Site Admin → Security

Add **Security** to the Site Admin menu. Only site administrators can open the page, read or change its settings, or send a test alert. Keep email provider and sender settings under **Email Configuration**.

### Rate limits and abuse detection

Let administrators edit five site-wide thresholds. Show the time window, default, and consequence beside each field.

| Setting | Default per instance | Action at the default setting |
| --- | --- | --- |
| Requests per IP | 1,200 per minute | Reject further requests from that IP until the window ends |
| Requests per account | 300 per minute | Throttle the account for 5 minutes on request 301 |
| Distinct failed API paths per account | 50 per minute | Restrict the account for 1 hour on the 50th distinct failure |
| Denied administrator operations per account | 3 in 5 minutes | Flag the account on the third denial without blocking access |
| Blocked internal network attempts per account | 2 in 5 minutes | Suspend the account for 24 hours on the second block |

Keep time windows, actions, restriction durations, and escalation rules fixed. Leave trusted proxies, signup limits, and separate MCP and OAuth limits unchanged.

Store the five thresholds in PostgreSQL with the defaults above. Remove their environment variable overrides entirely. Validate whole numbers on the server. Allow 120–100,000 requests per IP, 60–10,000 requests per account, 5–500 distinct failed paths, 2–100 administrator denials and 2–100 internal network blocks. The request minimums leave room for normal page loads. The distinct-path maximum bounds memory use per account. Save all five together. Reject stale edits so one administrator cannot silently overwrite another’s changes. **Restore defaults** fills in the five defaults for review before saving. Saving limits leaves email settings unchanged.

### Applying limit changes

Load the thresholds into memory on each instance at startup. Request handlers read the limits from a single in-memory snapshot (`:persistent_term`) without querying the database for settings.

After a successful commit, refresh the local snapshot and notify other instances through Phoenix PubSub to reload from PostgreSQL. Check for missed updates once a minute in the background. If a refresh fails, keep the last valid snapshot and retry. No server restart is required.

Apply new thresholds on subsequent checks. Preserve active counter windows and recorded signals. Changing a limit alone never creates an incident, lifts a restriction, or changes its expiry.

### Security alerts by email

Move **Security alerts** from **Email Configuration** to **Security**. Keep its controls independent of the limits form.

- **Enable security alerts** is off by default, including on existing installations. Disabling alerts keeps the recipient list and leaves account enforcement unchanged.
- **Recipients** accepts one or more email addresses, including external addresses and distribution lists. Validate addresses, remove duplicates, and require at least one valid address before enabling alerts. Keep this list separate from the sender address.
- **Send test alert** sends a sample to the configured recipients even when alerts are off. Use sample data without creating an incident. Tell the administrator if email delivery is not configured.

When enabled, send each configured recipient one email per recorded flag, suspension, ban, or escalation. A flag followed by a suspension produces two alerts. Repeated requests that leave the decision unchanged must not produce additional alerts.

Include the account ID, action, triggering rule, count, time window, expiry when applicable, and a link to review the account in Site Admin. The link still requires site administrator access. Keep credentials, request bodies, and raw request URLs out of emails.

Use the existing email provider and Oban mailer queue. Retry failed deliveries without resending to recipients who already received the alert. Skip queued incident alerts if alerts have since been disabled or the recipient has been removed. Missing email configuration, queue failures, and delivery failures must never delay or roll back enforcement.

## PR checklist

Check off each item as soon as implementation is complete and its acceptance checks pass, even before committing. Add the PR link when available.

- [x] **PR 1 — Account restrictions and incident history.** [#6207](https://github.com/operately/operately/pull/6207) Add durable account state, incident records, and an audit trail. Implement transitions, expiry, and severity ordering in one shared operation. Test concurrent decisions, repeated events, expiry, and preservation of company memberships and ownership.
- [x] **PR 2a — Credential versioning and revocation utilities.** [#6208](https://github.com/operately/operately/pull/6208) Share session cleanup with account deletion and reuse MCP grant revocation. Test credential rotation and cleanup across two companies while preserving another account’s access.
- [x] **PR 2b — Authentication and credential issuance.** [#6208](https://github.com/operately/operately/pull/6208) Check account state at sign-in, company creation, credential issuance, and refresh. Check credential versions for signed approvals and sockets. Test temporary restrictions and fresh sign-in after restoration.
- [x] **PR 2c — Request enforcement and automatic revocation.** [#6208](https://github.com/operately/operately/pull/6208) Enforce restrictions on authenticated requests. Revoke credentials and disconnect sockets when suspension or a ban takes effect. Test active sockets, pending approvals, concurrent token refresh, and restoration.
- [x] **PR 3 — Site administrator controls.** [#6209](https://github.com/operately/operately/pull/6209) Extend the admin API and Accounts screen. Test administrator permissions, manual suspension, dismissal, restoration, and confirmation of two distinct incidents. Confirming the same incident twice must never trigger a ban.
- [x] **PR 4a — Email alert infrastructure.** [#6245](https://github.com/operately/operately/pull/6245) Store the site-wide alert setting and recipient list. Keep alerts off by default on new and existing installations. Connect recorded decisions to a translated email template and an Oban worker. Verify each recipient gets one email per flag, suspension, ban, or escalation. Test retries, duplicate prevention, redaction, and skipping queued alerts after disabling alerts or removing a recipient. Verify enforcement still works if the queue or email provider is unavailable.
- [x] **PR 4b — Site admin configuration.** [#6247](https://github.com/operately/operately/pull/6247) Add the admin API and translated **Security alerts** section under **Site Admin → Email Configuration**. Let site administrators enable alerts, manage recipients, and send a test email through the mailer from PR 4a. Test permissions, address validation, duplicate removal, and preserving recipients when alerts are off. Verify a test email works with alerts off, creates no incident, and reports missing email configuration.
- [x] **PR 5a — Shared ETS rate limiter.** [#6221](https://github.com/operately/operately/pull/6221) Extract the fixed-window counters and cleanup from MCP. Preserve MCP settings, limits and response formats. Test window expiry, concurrent requests, independent rules and existing MCP behavior. Add no new enforcement.
- [x] **PR 5b — Endpoint IP limit.** [#6222](https://github.com/operately/operately/pull/6222) Before parsing request bodies, allow 1,200 requests per IP per minute per instance on covered routes. Test trusted proxies, shared IPs, route exclusions, HTTP 429 and `Retry-After`. Never create an account incident for an IP limit.
- [x] **PR 5c — Account request volume.** [#6234](https://github.com/operately/operately/pull/6234) Count each eligible authenticated request once across companies, sessions and tokens. Throttle for five minutes on request 301 in a minute. Test mixed web, CLI and MCP traffic, support sessions and exclusions. Verify a restart clears counters while recorded restrictions persist.
- [x] **PR 5d — Distinct failed API paths.** [#6238](https://github.com/operately/operately/pull/6238) Count normalized paths returning 400 or 404 after dispatch, with bounded storage and expiry cleanup. Test repeated paths, resource IDs and query strings. Replay a synthetic 343-request burst with 305 distinct failing paths and verify the one-hour restriction takes effect after the 50th distinct failure.
- [x] **PR 6a — Denied administrator access.** [#6240](https://github.com/operately/operately/pull/6240) Flag the acting account on its third authorization denial in five minutes across site-admin operations, including support session creation. Test that this signal alone leaves access unchanged, repeated denials produce one flag per window, and anonymous requests and ordinary company permission errors do not count.
- [x] **PR 6b — Blocked internal network access and escalation.** [#6243](https://github.com/operately/operately/pull/6243) Suspend the account for 24 hours on the second confirmed internal network block in five minutes during OAuth client metadata fetches. Count only authenticated, CSRF-protected submissions of a blocked client ID. Exclude link visits, ordinary fetch failures, and client IDs that Operately supplied in a signed form, since DNS can change after the page loads. Test that two independent qualifying signals within one hour produce one suspension pending review and revoke access. Verify that high request volume and signals outside that hour do not trigger escalation.
- [x] **PR 7a — Dedicated Security page.** Add **Site Admin → Security** and move the translated security alert controls there. Verify menu navigation, site administrator permissions, saved recipients, and test delivery. Confirm email provider settings remain under **Email Configuration**.
- [x] **PR 7b — Store and reload limits.** Replace the five environment overrides with validated database settings and an in-memory snapshot on each instance. Test defaults, bounds, persistence across restarts, and request checks without settings queries. Verify automatic reload across instances, recovery from missed notifications, and preservation of active counters and restrictions. Failed saves must leave the cached limits unchanged.
- [ ] **PR 7c — Edit limits in Site Admin.** Add site-admin-only read and update APIs and a translated **Rate limits and abuse detection** form on **Security**. Show each rule’s window and consequence. Test permissions, validation, stale edits, saving, and restoring defaults. Verify saved limits take effect without restarting or changing alert settings.
