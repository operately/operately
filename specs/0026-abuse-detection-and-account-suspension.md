# Abuse detection and account suspension

Detect automated abuse across Operately, restrict the account responsible, and alert site administrators. A single account must have the same restrictions across all companies, sessions, and API tokens.

In the December 21 incident, one account made 343 requests in a minute. Of those, 305 returned 400 or 404 across 305 distinct paths. The account also attempted to start an administrator support session and triggered the internal network protection on OAuth client metadata requests. The rules below should interrupt a similar incident during the first burst.

## Shared rate limiter

Use one [shared rate limiter](../app/lib/operately/rate_limit.ex) for MCP and request monitoring. Reuse the supervised ETS table, configurable fixed windows, and expiry cleanup. Keep separate counters for each rule. The [MCP module](../app/lib/operately/mcp/rate_limit.ex) owns its existing settings so disabling MCP limits does not disable other rules.

1. **Before authentication, per IP.** In `OperatelyWeb.Endpoint`, check the client IP before parsing request bodies on API, admin API, sign-in, OAuth, and MCP routes. This covers anonymous and authenticated traffic. Use the peer address unless a trusted proxy supplies the client address. Skip static assets, health checks, webhooks, and sign-out. As a starting limit, allow 1,200 requests per IP per minute per instance. Return HTTP 429 with `Retry-After` until the window ends. An IP limit never creates an account incident.
2. **After authentication, per account.** Run the same plug once `current_account` is available in each pipeline. Count each incoming request once per account across web, CLI, external API, MCP, authenticated OAuth, and admin routes. All companies, sessions, tokens, and grants for that account share the counter on that instance. Attribute support sessions to the acting administrator. Skip anonymous requests, sign-out, and requests already blocked by an active restriction.

Preserve the existing MCP tool limits per grant, OAuth limits per IP and client, and client metadata fetch limits per client. Keep their current thresholds and response formats. Leave signup limits unchanged.

Each application instance counts independently. Traffic split across instances can reach a higher total, and a restart clears local counters. Bound the distinct-path sets and prune expired entries. Store account restrictions, suspensions, bans, and incident history in PostgreSQL so decisions apply across instances and survive restarts. The first version requires no Redis or distributed counter service.

## Account detection rules

Use configurable thresholds. Apply the strongest matching action. A weaker rule or a retry must never shorten or extend an existing restriction.

| Signal | Proposed default | Action |
| --- | --- | --- |
| High request volume | More than 300 requests in 60 seconds | Throttle for 5 minutes |
| Many distinct failed requests | 400 or 404 responses on 50 distinct API paths in 60 seconds | Restrict for 1 hour |
| Denied administrator access | 3 authorization denials on site-admin operations in 5 minutes, including support session creation | Flag for investigation and alert administrators |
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

Send one Discord alert per flag, suspension, ban, or escalation through the existing Oban notification pattern. Include the account ID, action, rule, counts, time window, expiry, and a link to the admin record. Keep credentials, request bodies, and raw URLs out of alerts. A delivery failure must never delay enforcement.

## PR checklist

Check off each item as soon as implementation is complete and its acceptance checks pass, even before committing. Add the PR link when available.

PRs 6a and 6b reuse the shared rate limiter and account restriction logic. Discord alerts remain deferred to PR 4, which will verify delivery for both signals and escalations.

- [x] **PR 1 — Account restrictions and incident history.** [#6207](https://github.com/operately/operately/pull/6207) Add durable account state, incident records, and an audit trail. Implement transitions, expiry, and severity ordering in one shared operation. Test concurrent decisions, repeated events, expiry, and preservation of company memberships and ownership.
- [x] **PR 2a — Credential versioning and revocation utilities.** [#6208](https://github.com/operately/operately/pull/6208) Share session cleanup with account deletion and reuse MCP grant revocation. Test credential rotation and cleanup across two companies while preserving another account’s access.
- [x] **PR 2b — Authentication and credential issuance.** [#6208](https://github.com/operately/operately/pull/6208) Check account state at sign-in, company creation, credential issuance, and refresh. Check credential versions for signed approvals and sockets. Test temporary restrictions and fresh sign-in after restoration.
- [x] **PR 2c — Request enforcement and automatic revocation.** [#6208](https://github.com/operately/operately/pull/6208) Enforce restrictions on authenticated requests. Revoke credentials and disconnect sockets when suspension or a ban takes effect. Test active sockets, pending approvals, concurrent token refresh, and restoration.
- [x] **PR 3 — Site administrator controls.** [#6209](https://github.com/operately/operately/pull/6209) Extend the admin API and Accounts screen. Test administrator permissions, manual suspension, dismissal, restoration, and confirmation of two distinct incidents. Confirming the same incident twice must never trigger a ban.
- [ ] **PR 4 — Discord alerts.** Enqueue notifications with the recorded decision. Test retries, duplicate signals, redaction, and enforcement when Discord is unavailable or unconfigured.
- [x] **PR 5a — Shared ETS rate limiter.** [#6221](https://github.com/operately/operately/pull/6221) Extract the fixed-window counters and cleanup from MCP. Preserve MCP settings, limits and response formats. Test window expiry, concurrent requests, independent rules and existing MCP behavior. Add no new enforcement.
- [x] **PR 5b — Endpoint IP limit.** [#6222](https://github.com/operately/operately/pull/6222) Before parsing request bodies, allow 1,200 requests per IP per minute per instance on covered routes. Test trusted proxies, shared IPs, route exclusions, HTTP 429 and `Retry-After`. Never create an account incident for an IP limit.
- [x] **PR 5c — Account request volume.** [#6234](https://github.com/operately/operately/pull/6234) Count each eligible authenticated request once across companies, sessions and tokens. Throttle for five minutes on request 301 in a minute. Set `OPERATELY_ACCOUNT_RATE_LIMIT_PER_MINUTE` to override the default of 300 per instance. Test mixed web, CLI and MCP traffic, support sessions and exclusions. Verify a restart clears counters while recorded restrictions persist.
- [x] **PR 5d — Distinct failed API paths.** [#6238](https://github.com/operately/operately/pull/6238) Count normalized paths returning 400 or 404 after dispatch, with bounded storage and expiry cleanup. Set `OPERATELY_DISTINCT_FAILURE_LIMIT_PER_MINUTE` to override the default of 50 per instance. Test repeated paths, resource IDs and query strings. Replay a synthetic 343-request burst with 305 distinct failing paths and verify the one-hour restriction takes effect after the 50th distinct failure.
- [x] **PR 6a — Denied administrator access.** [#6240](https://github.com/operately/operately/pull/6240) Flag the acting account on its third authorization denial in five minutes across site-admin operations, including support session creation. Set `OPERATELY_ADMIN_DENIAL_LIMIT_PER_5_MINUTES` to override the default of 3 per instance. Test that this signal alone leaves access unchanged, repeated denials produce one flag per window, and anonymous requests and ordinary company permission errors do not count.
- [x] **PR 6b — Blocked internal network access and escalation.** Suspend the account for 24 hours on the second confirmed internal network block in five minutes during OAuth client metadata fetches. Set `OPERATELY_INTERNAL_NETWORK_BLOCK_LIMIT_PER_5_MINUTES` to override the default of 2 per instance. Count only authenticated, CSRF-protected submissions of a blocked client ID. Exclude link visits, ordinary fetch failures, and client IDs that Operately supplied in a signed form, since DNS can change after the page loads. Test that two independent qualifying signals within one hour produce one suspension pending review and revoke access. Verify that high request volume and signals outside that hour do not trigger escalation.
