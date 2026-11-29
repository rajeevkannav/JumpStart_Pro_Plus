# JumpStart Pro Plus

A clean-room Rails 8 SaaS starter built feature-by-feature from GitHub Issues by **[ProductionLine (`mogra`)](https://github.com/rajeevkannav/ProductionLine)** v0.2.0, deployed to **Railway** (free plan) with a **Neon** free Postgres database.

## Demo account
To create a demo account, set the following environment variables in your Railway project:
- `DEMO_EMAIL`: The email address for the demo user.
- `DEMO_PASSWORD`: A secure password (12+ characters).

Then run `bin/rails db:seed` by hand (seeding never runs automatically on deploy). Each run creates or updates the demo user and, without duplicating anything, a "Demo Team" account they own with two demo members (`demo-member-1@example.com` as admin, `demo-member-2@example.com` as member, with random passwords that are never printed), one pending invitation and one published announcement. Set `DEMO_STAFF=true` to make the demo user staff.

## How it works

Open an issue with the **Feature** or **Bug** template. `mogra` routes it to a stack, builds the change on `mogra/issue-<N>`, opens a PR, and an independent verifier runs Minitest, RuboCop, Brakeman, bundler-audit, Gitleaks, Playwright a11y/reflow, and SBOM. When all gates pass it merges to `main` and Railway auto-deploys; `mogra` checks `/up` and comments the live URL.

Web ships first. Android and iOS issues start once auth, multi-tenancy, API v1, and the Hotwire Native path-configuration endpoints are live on Railway.

## Setup

### 1. Repository settings
- **Settings → Actions → General:** Workflow permissions **Read and write**; enable **Allow GitHub Actions to create and approve pull requests**.
- **Settings → General → Pull Requests:** enable **Allow auto-merge**.
- **Settings → Code security:** enable **Private vulnerability reporting** and **Dependabot alerts**.

### 2. Secrets (never commit)

```sh
gh secret set MOGRA_BOT_TOKEN -R rajeevkannav/JumpStart_Pro_Plus
gh secret set GEMINI_API_KEY -R rajeevkannav/JumpStart_Pro_Plus
```

| Secret | When | Purpose |
| :--- | :--- | :--- |
| `MOGRA_BOT_TOKEN` | Now | Fine-grained PAT: Contents, Issues, Pull requests R/W; Metadata R |
| `GEMINI_API_KEY` | Now | Default `gemini-cli` harness |
| `RAILS_MASTER_KEY` | Before the first issue | 32 hex characters. Never committed |
| `RAILWAY_APP_URL` | After Railway setup | Public URL |
| `DEMO_EMAIL`, `DEMO_PASSWORD` | Optional | Demo account credentials |

### 3. Neon + Railway (no credit card)
1. **Neon:** create a project (AWS US West), then copy the **direct** connection string.
2. **Railway:** **New Project → Deploy from GitHub repo** → this repo.
3. Service **Variables:** `DATABASE_URL` (Neon string), `RAILS_MASTER_KEY`, `PORT=80`, `DEMO_EMAIL`, `DEMO_PASSWORD`.

### 4. Billing with Stripe (test mode only, optional)
Billing stays off, and every billing page and the webhook endpoint answer 404, until **test-mode** keys are set. Live keys (`pk_live_`/`sk_live_`) are refused: billing stays off and the log says so in one line.

| Variable | Value |
| :--- | :--- |
| `STRIPE_PUBLIC_KEY` | Stripe **test** publishable key (`pk_test_…`) |
| `STRIPE_SECRET_KEY` | Stripe **test** secret key (`sk_test_…`) |
| `STRIPE_PRICE_PRO_MONTHLY`, `STRIPE_PRICE_PRO_YEARLY` | Test-mode price ids (`price_…`); a plan without one is hidden |
| `STRIPE_PRICE_SUPPORT_PACK` | Test-mode **one-time** price id (`price_…`) of the Support pack; without it the pack is hidden and its pages return 404 |
| `STRIPE_WEBHOOK_SECRET` | Signing secret of the webhook endpoint below (`whsec_…`) |

**Webhook endpoint** (keeps subscriptions in sync when they renew, fail, or are cancelled in Stripe):
1. In the Stripe Dashboard, switch on **Test mode**, then open **Developers → Webhooks → Add endpoint**.
2. **Endpoint URL:** `https://<your Railway domain>/pay/webhooks/stripe`.
3. **Events to send:** `checkout.session.completed`, `customer.subscription.created`, `customer.subscription.updated`, `customer.subscription.deleted`, `invoice.payment_succeeded`, `invoice.payment_failed`, `charge.succeeded`, `charge.failed`, `charge.refunded` (the charge events fill the **Invoices** list on the billing page).
4. After saving, click **Reveal** under **Signing secret** and copy the `whsec_…` value.
5. In Railway, open the service → **Variables** → add `STRIPE_WEBHOOK_SECRET` with that value. Railway redeploys the service.
6. Back in Stripe, use **Send test webhook** (or `stripe trigger customer.subscription.updated` with the Stripe CLI) and check that the delivery shows `200`.

How it behaves:
- A request without a valid `Stripe-Signature` for `STRIPE_WEBHOOK_SECRET` gets `400` and changes nothing. With no secret set, the endpoint returns `404`.
- Each event is stored (`Pay::Webhook`, plus a `stripe_events` row keyed by the Stripe event id) before a background job applies it. Active Job runs in-process here, so if the app sleeps or restarts before the job runs, the event is applied when Stripe re-delivers it or when the next webhook arrives. The same event twice changes nothing, and an older event that arrives after a newer one is skipped.
- A cancelled subscription keeps its plan until the paid period ends, then the account is back on **Free**. A failed renewal shows the owner a "Payment failed" banner on the billing page until a payment succeeds.

**Billing portal:** the owner's billing page has **Open billing portal** (sudo required), which opens Stripe's hosted portal to update the card, download invoices or cancel, then returns to the billing page. In the Stripe Dashboard (test mode), save the portal settings once under **Settings → Billing → Customer portal**, or Stripe refuses to open it. Cancelling there "at period end" shows **Cancels on <date>** on the billing page once the webhook arrives.
- For local testing, run `stripe listen --forward-to localhost:3000/pay/webhooks/stripe` and set `STRIPE_WEBHOOK_SECRET` to the secret it prints.

**Support pack and receipts:**
- The owner's billing page offers a **Support pack**, a one-time purchase through Stripe Embedded Checkout (`mode: payment`, sudo required). In Stripe (test mode), create a product with a **one-off** price and set `STRIPE_PRICE_SUPPORT_PACK` to its id.
- Every successful charge (support pack or subscription) gets a PDF receipt with the account name, billing email, amount, date and the card's last 4 digits only. The owner downloads it from **Receipts** on the billing page (`/accounts/:account_id/billing/receipts/:id.pdf`). Everyone else gets a 404.
- The receipt is also emailed to the billing email when the `charge.succeeded` webhook arrives, once per charge even if Stripe delivers the event more than once. It is sent through Resend once `RESEND_API_KEY` is set (see below); if sending fails, the receipt stays unsent and is retried.

### 5. Email with Resend (optional)
Free hosts block outbound SMTP, so production sends email over HTTPS through [Resend](https://resend.com)'s API. Without `RESEND_API_KEY` the app works as before: no email is sent, and the log has one line per skipped email.

| Variable | Value |
| :--- | :--- |
| `RESEND_API_KEY` | Resend API key (`re_…`), with **Sending access**. Never committed; it is filtered from logs and error messages |
| `MAIL_FROM` | Sender, e.g. `JumpStart <mail@your-domain.com>`. Default: `JumpStart <onboarding@resend.dev>` (Resend's test sender, which only delivers to your own Resend account's email until you verify a domain) |
| `APP_HOST` | Public host used in email links, e.g. `your-app.up.railway.app` (no `https://`) |

1. In Resend, open **API Keys → Create API key** and copy it; to send to anyone, verify your domain under **Domains** and use it in `MAIL_FROM`.
2. In Railway, add the three variables to the service. Railway redeploys it.
3. Request a password reset for your own email and check it arrives.

Password resets, email confirmations, invitations and receipts all go through Resend. A Resend error raises, so mail sent in the background (`deliver_later`) is retried with backoff (up to 5 attempts); invitations and sign-up confirmations never fail the request because of mail.

### 6. Live notifications (Action Cable on Solid Cable)
The notification bell updates without a page reload: each new notification is broadcast over Turbo Streams to its recipient's own signed stream. Action Cable uses Solid Cable, so messages sit in the `solid_cable_messages` table in the same Neon database; no Redis or extra service is needed.

To keep the free tier asleep when idle (`config/cable.yml`, `config/initializers/solid_cable_idle.rb`):

- Solid Cable polls for new messages at most once a second (`polling_interval: 1.second`).
- It polls only while at least one browser is connected. When the last tab closes, the polling thread stops; the next visitor starts it again. Sending a notification while nobody is connected only writes one row (kept for a day) and starts no polling.

If nobody is connected, nothing is lost: the bell is rendered from the database on every page load.

### 7. Email notifications
Each user picks which notifications are also emailed at `/settings/notifications` (linked from settings and the notifications inbox). In-app notifications are always created. By default, failed payments and role changes are emailed; accepted invitations and new subscriptions are not. The switches live in `users.notification_preferences` (JSON). A type that was never saved uses its default, so existing users need no backfill.

Emails go through `NotificationMailer` with `deliver_later`, so they use Resend like the other mail. They are sent only after the change commits, only to confirmed addresses, and the switch is checked again at send time. Every email links to `/settings/notifications`.

## Accessibility checks
`npm run test:e2e` runs Playwright (Chromium) against the app in the test environment, on the test database and a spare port (`E2E_PORT`, default 3217). It visits every core page signed out, signed in and as staff, at 1280px and 320px wide, and fails on any axe violation (WCAG 2.0/2.1/2.2 A and AA) or any horizontal overflow. Test users and their password are generated at run time; the test database is emptied before and after the run, so Minitest fixtures load cleanly afterwards.

## License
[MIT](LICENSE)