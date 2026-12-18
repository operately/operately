# OIDC Single Sign-On

Self-hosted instances can offer browser sign-in through an OpenID Connect provider such as Authentik. The configuration applies to the entire instance. Only configure a provider you trust to verify the email addresses of existing account holders.

![Example sign-in button with Authentik as the configured provider](images/oidc-sign-in.png)

## Environment Variables

| Variable | Description | Default | Required |
|----------|-------------|---------|----------|
| `OIDC_ISSUER_URL` | Issuer URL. Discovery is loaded from `<issuer>/.well-known/openid-configuration`. Must be `https://` in production | - | Yes |
| `OIDC_CLIENT_ID` | Client ID registered with the provider | - | Yes |
| `OIDC_CLIENT_SECRET` | Client secret (confidential client) | - | Yes |
| `ALLOW_LOGIN_WITH_OIDC` | Offer SSO login (`yes`/`no`) | `no` | Yes |
| `ALLOW_SIGNUP_WITH_OIDC` | Create an account for an unknown SSO user without an invite (`yes`/`no`) | `no` | No |
| `OIDC_PROVIDER_NAME` | Label on the login button | `SSO` | No |
| `OIDC_REQUIRE_VERIFIED_EMAIL` | Refuse identities whose `email_verified` claim is not true (`yes`/`no`) | `yes` | No |
| `OPERATELY_HOST`, `OPERATELY_URL_SCHEME` | Used to build the callback URL | - / `https` | Yes |

With OIDC enabled and both `ALLOW_LOGIN_WITH_EMAIL` and `ALLOW_LOGIN_WITH_GOOGLE` off, the login page sends people straight to the provider.

## Provider Requirements

- **Scopes:** `openid`, `email`, `profile`. Operately takes the person's name from the `name` claim.
- **Redirect URI:** `https://<host>/accounts/auth/oidc/callback`, matched exactly.
- **Post-logout redirect URI:** `https://<host>/logged_out`. On logout, Operately calls the provider's end-session endpoint with `id_token_hint` and `post_logout_redirect_uri`.
- **`email_verified`:** must be true, unless `OIDC_REQUIRE_VERIFIED_EMAIL=no`.
- **Account linking:** the first SSO login of an unknown identity links to an existing account with the same email; after that the account is tied to the issuer and subject.

## Authentik

**Minimum supported version: Authentik 2026.5.** Typed post-logout redirect URIs arrived in 2026.5 (goauthentik/authentik#20011). Earlier versions ignore `post_logout_redirect_uri`, so logout ends on Authentik's own page instead of returning to Operately.

Use the following settings for the OAuth2/OpenID provider.

- client type **confidential**.
- redirect URIs `https://<host>/accounts/auth/oidc/callback` (type **Authorization**, strict) and `https://<host>/logged_out` (type **Logout**, strict).
- a signing key, and **Include claims in id_token** on.
- scope mappings for `openid`, `profile` and an `email` mapping that returns `email_verified: true` only for verified addresses. Disabling this check allows an unverified address to link to an existing account.

## Reverse Proxy

Run Operately behind a proxy that sets `X-Forwarded-Proto` and `X-Forwarded-Port` and does not pass through client-supplied `X-Forwarded-*` headers. Operately uses those headers when processing the OIDC request and callback.

## Testing with a mock provider

Use the test overlay only in development. Start the local services with the overlay, build test assets and run the opt-in provider tests.

```sh
export COMPOSE_FILE=docker-compose.yml:docker-compose.oidc-test.yml
./devenv up
make test.build
./devenv bash -c 'cd app && CI=true mix test test/features/oidc_login_test.exs --include oidc_e2e'
```
