# SaaS Admin Panel

Site administrators can use the admin panel at `/admin` to view registered
companies, manage accounts, and configure security across the site.

## Security

Open **Site Admin → Security** to change the limits or set up email alerts.
Each server counts requests separately. Account restrictions apply across
all servers, companies, sessions, and API tokens for that account.

| Default threshold | What happens |
| --- | --- |
| More than 1,200 requests per IP in a minute | The server rejects further requests from that IP until the window ends. |
| More than 300 requests per account in a minute | Operately throttles the account for 5 minutes. |
| 50 distinct API paths returning 400 or 404 in a minute | Operately restricts the account for 1 hour. |
| 3 denied site admin operations in 5 minutes | Operately flags the account for review and leaves access unchanged. |
| 2 blocked internal network attempts during OAuth client metadata checks in 5 minutes | Operately suspends the account for 24 hours. |

Saved limits take effect across servers without a restart. Changing a limit
leaves existing restrictions in place. **Restore defaults** fills in the
values above for review. Select **Save changes** to apply them.

### Email alerts

Alerts are off by default. Enabling them sends email when Operately flags,
suspends, or bans an account, or increases a restriction. Turning alerts off
leaves enforcement in place.

Configure the provider and sender under **Email Configuration**. Under
**Security alerts**, save a comma-separated list of **Recipients**. You can
use **Send test alert** even while alerts are off.

### Review restrictions

In **All Accounts**, open the account menu and select **Review restrictions**
to see the incident history. Operately suspends an account pending review
if it reaches two different thresholds for failed API paths, denied admin
operations, or blocked internal network attempts within one hour.
Confirming a second distinct incident permanently bans the account.

**Dismiss incident** lifts only that incident's restrictions. **Restore access**
lifts all active restrictions on the account. After a suspension or ban,
the user must sign in again and replace revoked tokens.

See the [abuse detection spec](../specs/0026-abuse-detection-and-account-suspension.md) for the full rules.

## Promoting a user account to an admin account

To promote a user account to an admin account, you need to have access to the
application console. In the console, run the following command:

```bash
account = Operately.People.get_account_by_email(<email>)
Operately.People.Account.promote_to_admin(account)
```

In production, you can open a remote IEx shell with:

```bash
docker compose exec app /opt/operately/bin/operately remote
```
