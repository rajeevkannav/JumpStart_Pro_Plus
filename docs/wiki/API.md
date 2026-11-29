# API

A JSON API (version 1) lets scripts, integrations and the mobile apps act as you. You authenticate with a **personal API token** sent as a Bearer header. The full reference, with every endpoint, parameter and error, is at [`/docs/api`](https://jumpstartproplus-production.up.railway.app/docs/api) (**API docs** in the footer).

## What it is for

| Endpoint | Returns |
| :--- | :--- |
| `GET /api/v1/me` | The user the token belongs to |
| `GET /api/v1/accounts` | Every account you belong to, personal first, with your role and the account's plan |
| `GET /api/v1/accounts/:id` | One of your accounts; any other id is a 404 |
| `POST /api/v1/auth` | Sign in with email and password (plus a 2FA code if on) for a new token, as the mobile apps do |
| `DELETE /api/v1/auth` | Sign out: revokes the token used for the request |

## Try it on the demo

### Create a token

1. Sign in and open **Sessions** › **API tokens** ([`/settings/api_tokens`](https://jumpstartproplus-production.up.railway.app/settings/api_tokens)).
2. Choose **New API token** and confirm your password if asked.
3. Enter a **Name** (what it's for, e.g. "Reporting script") and pick an **Expiration**: **30 days**, **90 days**, **1 year** or **Never**.
4. Choose **Create token**.
5. On **Copy your API token**, choose **Copy token**. *This is the only time it will be shown.* Then choose **I've saved my token**.

Tokens start with `jsp_`. The examples below use the placeholder `jsp_YOUR_TOKEN`; put your own token in an environment variable rather than typing it into commands you might share:

```sh
export JSP_TOKEN='paste your token here'
```

### Call `/api/v1/me`

```sh
curl https://jumpstartproplus-production.up.railway.app/api/v1/me \
  -H "Authorization: Bearer $JSP_TOKEN"
```

Expect `200 OK` and JSON like:

```json
{
  "id": 1,
  "name": "you",
  "email": "you@example.com",
  "two_factor_enabled": false,
  "created_at": "2026-01-15T09:30:00Z"
}
```

### Call `/api/v1/accounts`

```sh
curl https://jumpstartproplus-production.up.railway.app/api/v1/accounts \
  -H "Authorization: Bearer $JSP_TOKEN"
```

Expect your accounts, personal first:

```json
{
  "accounts": [
    { "id": 1, "name": "you@example.com", "personal": true, "role": "owner", "plan": { "id": "free", "name": "Free" } },
    { "id": 7, "name": "Example Team", "personal": false, "role": "member", "plan": { "id": "free", "name": "Free" } }
  ]
}
```

Fetch one with its id: `curl https://jumpstartproplus-production.up.railway.app/api/v1/accounts/7 -H "Authorization: Bearer $JSP_TOKEN"`. Asking for an account you don't belong to answers `404` with `{"error": "not_found"}`.

### Revoke a token

1. Go back to **API tokens**. Each token shows **Active**, **Expired** or **Revoked**, when it was created and when it was last used.
2. Choose **Revoke** next to it, confirm your password if asked, and accept *"Revoke "…"? Anything using it will stop working."*
3. Expect *""…" is revoked."* The same `curl` now answers `401` with `{"error": "unauthorized"}`.

Tokens created by signing in through the API (for example by the Android app) are listed here too, named after the device, and you can revoke them the same way.

## Limits

- 60 requests a minute per token, across all endpoints; over it the API answers `429` with `{"error": "rate_limited"}`.
- Up to 25 active tokens per user.
- A missing, malformed, expired or revoked token answers `401`.
- The API is read-only apart from sign-in and sign-out.
- Revoked and expired tokens are deleted 90 days later (see [[Operations|Operations]]).
- Never commit a token or paste it into an issue. If one leaks, revoke it straight away.
