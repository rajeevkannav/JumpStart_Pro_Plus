# Operations

How a deployment keeps itself small and healthy on a free hosting plan: scheduled retention cleanup, a database-size watchdog, optional demo seeds and a note on backups. Most of this runs in the background; visitors only notice that old data disappears.

## What it is for

The live demo runs on one web service and one small PostgreSQL database (Neon's free tier stops at 512 MB). Background jobs and caches live in the same database, so nothing is allowed to grow forever.

## How the schedules run

The schedules below live in `config/recurring.yml` and are run by Solid Queue's scheduler. The scheduler only runs when the operator starts it, either inside the web process (`SOLID_QUEUE_IN_PUMA`, shown on the staff **Configuration** page) or as a separate `bin/jobs` process. The free-tier demo leaves it off so the service can sleep when idle; there, the operator runs the jobs by hand when needed, for example:

```sh
bin/rails runner "PruneStaleRecordsJob.perform_now"
bin/rails runner "PurgeDeletedUsersJob.perform_now"
bin/rails runner "DatabaseSizeWatchdogJob.perform_now"
```

## Retention cleanup

Two daily jobs delete or anonymise data nobody needs any more. Both work in batches and are safe to run again: a second run changes nothing.

| When (server time) | Job | What it removes |
| :--- | :--- | :--- |
| Daily, 3:15 | Purge deleted users | Users who deleted their account more than **30 days** ago are anonymised: email replaced, password, 2FA secret, recovery codes, sessions, tokens, connected accounts and notifications removed |
| Daily, 3:30 | Prune stale records | Invitations expired or accepted more than **30 days** ago; API tokens revoked or expired more than **90 days** ago; read notifications older than **90 days**; processed Stripe webhook events older than **90 days**; impersonation sessions that ended more than **1 day** ago |
| Hourly, minute 12 | Clear finished jobs | Finished background job records |

### Try it on the demo

1. Create an API token with **30 days** expiry and revoke it (see [[API|API]]). It stays listed as **Revoked** under **Sessions** › **API tokens**.
2. Mark a notification as read (see [[Notifications and What's New|Notifications-and-Whats-New]]).
3. What to expect: both stay visible for now; at the first cleanup run after the cut-off, the revoked token disappears from the list (90 days after you revoked it) and so does the read notification (90 days after it was created).

Unread notifications, active tokens and pending invitations are never pruned.

## Database-size watchdog

Every hour (minute 42, while the scheduler runs) a job reads the database size. At or above the warning threshold (`DATABASE_SIZE_WARN_MB`, default **400 MB**) it:

- sends every staff user an in-app notification, *"The database is … MB, at or above the … MB warning threshold. Purge or archive data before it reaches the plan limit."*, at most once a day;
- writes a warning to the logs.

Staff also see the current size, the threshold and the five largest tables on the staff dashboard (see [[Staff tools|Staff-Tools]]). Below the threshold the job does nothing.

## Demo seeds

The operator can load sample data so a visitor has something to explore. Seeds never run on deploy; they run only by hand, and only when `DEMO_EMAIL` and `DEMO_PASSWORD` (12+ characters) are set in the environment:

```sh
export DEMO_EMAIL=you@example.com
read -rs DEMO_PASSWORD && export DEMO_PASSWORD   # type it; nothing is echoed or saved in shell history
bin/rails db:seed
```

Add `DEMO_STAFF=true` to make the demo user staff. Each run creates or updates, without duplicating anything:

- the demo user (email confirmed),
- a **Demo Team** account owned by the demo user,
- two members, `demo-member-1@example.com` (Admin) and `demo-member-2@example.com` (Member), with random passwords that are never printed,
- a pending invitation to `demo-invitee@example.com`,
- a published announcement, *"Welcome to the JumpStart Pro Plus demo"*.

Never commit or share the demo password; set it as a secret on the host.

## Backups

The app does not take its own backups. On Neon, the free plan keeps a short point-in-time restore window for the database; check your Neon project's settings for the exact retention, and export with `pg_dump` against the `DATABASE_URL` if you need a copy you control. Treat the public demo as disposable: data can be pruned or reset at any time.

## Health check

`GET /up` returns `200` when the app has booted. The host uses it to decide when a deploy is healthy.

## Limits

- Schedules run only while the Solid Queue scheduler is running (see above); with it off, nothing is pruned until someone runs the jobs.
- Pruning can't be undone.
- The watchdog warns; it never deletes anything by itself.
