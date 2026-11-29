# JumpStart Pro Plus

JumpStart Pro Plus is an open-source, multi-tenant SaaS starter on Rails 8.1 and Hotwire. It includes the parts most SaaS apps rebuild from scratch: sign-in with two-factor and OAuth, personal and team accounts with roles and invitations, Stripe billing, notifications, a JSON API, an Android app built on Hotwire Native, and staff tools. It runs on PostgreSQL with Solid Queue, Solid Cache and Solid Cable, so production needs only one web service and one database. The live demo runs on Railway's free plan with a Neon database.

Built and verified, issue by issue, by **[ProductionLine (`mogra`)](https://github.com/rajeevkannav/ProductionLine)**.

**Live demo:** <https://jumpstartproplus-production.up.railway.app> (billing uses Stripe test mode only)

## Features

Each feature has a page in the [wiki](https://github.com/rajeevkannav/JumpStart_Pro_Plus/wiki).

| Feature | What you get |
| :--- | :--- |
| [Authentication](https://github.com/rajeevkannav/JumpStart_Pro_Plus/wiki/Authentication) | Sign-up with email confirmation, password reset, sudo mode, TOTP two-factor with recovery codes, GitHub and Google sign-in, session management, account deletion |
| [Accounts and teams](https://github.com/rajeevkannav/JumpStart_Pro_Plus/wiki/Accounts-and-Teams) | Personal and team accounts, owner/admin/member roles, invitations, ownership transfer, account switching |
| [Billing](https://github.com/rajeevkannav/JumpStart_Pro_Plus/wiki/Billing) | Stripe (test mode) through Pay: plans from `config/plans.yml`, Embedded Checkout, billing portal, one-time support pack, PDF receipts, webhooks |
| [Notifications](https://github.com/rajeevkannav/JumpStart_Pro_Plus/wiki/Notifications) | In-app bell with live updates, per-type email preferences |
| [Announcements](https://github.com/rajeevkannav/JumpStart_Pro_Plus/wiki/Announcements) | "What's New" posts written by staff, with unread markers |
| [API](https://github.com/rajeevkannav/JumpStart_Pro_Plus/wiki/API) | Personal API tokens and a JSON API v1, documented at `/docs/api` |
| [Hotwire Native and Android](https://github.com/rajeevkannav/JumpStart_Pro_Plus/wiki/Hotwire-Native-and-Android) | Path configuration endpoints and an Android app in `clients/android` |
| [Staff tools](https://github.com/rajeevkannav/JumpStart_Pro_Plus/wiki/Staff-Tools) | `/staff`: dashboard, users, audit log, impersonation, jobs dashboard, read-only configuration, announcements |
| [Data retention](https://github.com/rajeevkannav/JumpStart_Pro_Plus/wiki/Data-Retention) | Scheduled cleanup of stale records and a database-size watchdog for small free-tier databases |
| [Demo data](https://github.com/rajeevkannav/JumpStart_Pro_Plus/wiki/Demo-Data) | Idempotent seeds for a demo user, team, members, invitation and announcement |
| [SEO](https://github.com/rajeevkannav/JumpStart_Pro_Plus/wiki/SEO) | Page titles and meta tags, `sitemap.xml`, `robots.txt` |
| [Internationalization](https://github.com/rajeevkannav/JumpStart_Pro_Plus/wiki/Internationalization) | All user-facing text in `config/locales/*.yml` |
| [Accessibility](https://github.com/rajeevkannav/JumpStart_Pro_Plus/wiki/Accessibility) | Playwright + axe checks (WCAG 2.2 AA) and 320px reflow tests on every core page |

## Local setup

### Prerequisites

| Tool | Version | Pinned in |
| :--- | :--- | :--- |
| Ruby | 3.4.13 | `.ruby-version` |
| Node.js | 22.23.5 | `.node-version` |
| Yarn | 1.22.22 | `Dockerfile` (`YARN_VERSION`) |
| PostgreSQL | A local server (production uses Neon) | `config/database.yml` (`pg` gem `~> 1.1`) |

### Install and run

```sh
git clone https://github.com/rajeevkannav/JumpStart_Pro_Plus.git
cd JumpStart_Pro_Plus
bin/setup          # installs gems and JS packages, prepares the database, starts the server
bin/dev            # later runs: Rails server + esbuild + Tailwind watchers (Procfile.dev)
```

Open <http://localhost:3000> and sign up. Without `RESEND_API_KEY`, no email is sent; each skipped email is logged in one line.

### Tests

```sh
bin/rails test     # Minitest (models, controllers, integration, jobs, mailers) with coverage
yarn test:e2e      # Playwright: axe (WCAG 2.2 AA) and 320px reflow on every core page
```

`yarn test:e2e` runs the app in the test environment on a spare port (`E2E_PORT`, default 3217). It creates its own users with random passwords and empties the test database before and after the run.

### Optional integrations

Each integration stays off until its variables are set. Put them in your shell or a local `.env` (ignored by Git). Never commit values.

| Variables | What they enable |
| :--- | :--- |
| `STRIPE_PUBLIC_KEY`, `STRIPE_SECRET_KEY` | Billing. Test-mode keys only; live keys are refused and billing stays off. Without them every billing page returns 404 |
| `STRIPE_PRICE_PRO_MONTHLY`, `STRIPE_PRICE_PRO_YEARLY` | The paid plans in `config/plans.yml`; a plan without a price id is hidden |
| `STRIPE_PRICE_SUPPORT_PACK` | The one-time support pack |
| `STRIPE_WEBHOOK_SECRET` | The webhook endpoint `/pay/webhooks/stripe` (404 without it). Locally: `stripe listen --forward-to localhost:3000/pay/webhooks/stripe` |
| `RESEND_API_KEY`, `MAIL_FROM`, `APP_HOST` | Email over Resend's HTTP API (confirmations, resets, invitations, receipts, notifications). Without a key, emails are skipped with one log line each |
| `GITHUB_CLIENT_ID`, `GITHUB_CLIENT_SECRET` | "Sign in with GitHub" |
| `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` | "Sign in with Google" |
| `DATABASE_SIZE_WARN_MB` | Threshold for the staff database-size warning |
| `ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY`, `ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY`, `ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT` | Explicit encryption keys; otherwise they are derived from `secret_key_base` |

### Staff

No form can make anyone staff. Grant or revoke it from the command line:

```sh
bin/rails "staff:grant[person@example.com]"
bin/rails "staff:revoke[person@example.com]"
```

### Demo data

Set `DEMO_EMAIL` and `DEMO_PASSWORD` (12+ characters), optionally `DEMO_STAFF=true`, then run `bin/rails db:seed`. Each run creates or updates the demo user and a "Demo Team" with two members, a pending invitation and an announcement, without duplicating anything. Member passwords are random and never printed. Seeds never run on deploy.

## Deploying (Railway + Neon)

1. **Neon:** create a project and copy its **direct** (non-pooled) connection string.
2. **Railway:** New Project → Deploy from GitHub repo → this repository. `railway.toml` builds the `Dockerfile`, health-checks `/up` and lets the service sleep when idle.
3. **Service variables:** `DATABASE_URL`, `RAILS_MASTER_KEY`, `PORT=80`, plus any optional variables above (set `APP_HOST` to your Railway domain).
4. Deploy. `bin/docker-entrypoint` runs `rails db:prepare` on boot, so migrations apply automatically. Check that `/up` returns 200.
5. For billing, add a Stripe test-mode webhook endpoint at `https://<your domain>/pay/webhooks/stripe` and set `STRIPE_WEBHOOK_SECRET` to its signing secret.

### Android debug APK

The app opens the live demo by default. With JDK 17 and Gradle 8.11.1:

```sh
cd clients/android
gradle test lint assembleDebug
gradle assembleDebug -PappUrl=https://your-app.example   # point at another deployment (https only)
```

The APK is written to `clients/android/app/build/outputs/apk/debug/app-debug.apk`. See [`clients/android/README.md`](clients/android/README.md).

## Architecture and practices

```mermaid
flowchart LR
  B[Browser / Android app] -->|HTTPS| T[Thruster]
  T --> P[Puma + Rails]
  P -->|Turbo Drive, Frames, Streams| B
  P --> DB[(PostgreSQL / Neon)]
  P -->|perform_later| Q[Active Job]
  Q --> DB
  Q -->|Resend HTTP API| M[Email]
  S[Stripe webhooks] --> P
  P -->|Solid Cable| B
  DB --- SC[Solid Queue, Cache, Cable tables]
```

One web service and one database: Solid Queue, Solid Cache and Solid Cable keep their tables in the primary PostgreSQL database, so there is no Redis and no worker service. Recurring jobs (`config/recurring.yml`) run rarely, so the service can sleep when idle.

The code follows these conventions:

| Convention | Example |
| :--- | :--- |
| Tenant data is loaded through `Current.account`, never with an unscoped `find` | [`app/controllers/concerns/account_scoped.rb`](app/controllers/concerns/account_scoped.rb) |
| Anything a user may not see returns 404, not 403 | [`app/controllers/concerns/require_staff.rb`](app/controllers/concerns/require_staff.rb) |
| Sensitive actions (2FA, API tokens, deletion, ownership transfer, billing) require a recent password check (sudo mode) | [`app/controllers/concerns/require_sudo.rb`](app/controllers/concerns/require_sudo.rb) |
| Slow or external work runs in background jobs | [`app/jobs/stripe_webhook_job.rb`](app/jobs/stripe_webhook_job.rb) |
| Hotwire Native apps get the same pages; only presentation differs (no web chrome) | [`app/views/layouts/application.html.erb`](app/views/layouts/application.html.erb) |
| All user-facing text lives in locale files | [`config/locales/accounts.en.yml`](config/locales/accounts.en.yml) |
| Accessibility and 320px reflow are tests, not reviews | [`test/e2e/accessibility.spec.ts`](test/e2e/accessibility.spec.ts) |

## Testing and coverage

- **876 Minitest tests**, including integration tests proving one account cannot read, change or delete another account's data.
- **Line coverage: 96.30%** (2216 of 2301 lines), measured with [SimpleCov](https://github.com/simplecov-ruby/simplecov) on every `bin/rails test` run, parallel workers merged. The report is written to `coverage/index.html` (ignored by Git).
- The suite fails if coverage drops below **96%** (`minimum_coverage` in `test/test_helper.rb`).
- Playwright checks every core page signed out, signed in and as staff, at 1280px and 320px.

## Security

- **Static analysis and scanning:** Brakeman, bundler-audit, Gitleaks and CodeQL run on every pull request.
- **Content Security Policy:** [`config/initializers/content_security_policy.rb`](config/initializers/content_security_policy.rb), with Stripe origins allowed only where needed.
- **Encrypted attributes:** TOTP secrets use Active Record encryption.
- **Rate limits** on sign-in, password reset, sudo, two-factor and other sensitive endpoints.
- **API tokens** are shown once and stored only as SHA-256 digests.
- **Audit log** of staff actions, including impersonation.
- **Staff-only pages return 404** to everyone else, so they are not discoverable.
- Secrets come from environment variables only and are filtered from logs.

To report a vulnerability, see [SECURITY.md](SECURITY.md).

## Credits

Built and verified, issue by issue, by [ProductionLine (`mogra`)](https://github.com/rajeevkannav/ProductionLine).

## License

[MIT](LICENSE)
