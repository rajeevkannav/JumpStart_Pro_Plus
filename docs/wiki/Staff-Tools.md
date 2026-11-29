# Staff tools

Staff tools are the operator's back office at `/staff`: app-wide totals, a read-only user directory, an append-only audit log, impersonation, the background jobs dashboard, a read-only configuration page and the What's New editor.

> **Demo visitors cannot reach these pages.** Every `/staff` page answers `404 Not Found` to anyone who isn't staff, so they aren't even discoverable. This page describes what the operator of a deployment sees.

## Who is staff

Staff is a flag on a user, and **no form in the app can set it**. Only the operator, with shell access to the deployment, can grant or revoke it:

```sh
bin/rails "staff:grant[you@example.com]"
bin/rails "staff:revoke[you@example.com]"
```

The demo seeds can also create a staff demo user when the operator opts in with `DEMO_STAFF=true` (see [[Operations|Operations]]). Signed-in staff see a **Staff** link in the top bar.

## Try it (as staff on your own deployment)

### Dashboard

1. Choose **Staff** in the top bar ([`/staff`](https://jumpstartproplus-production.up.railway.app/staff)).
2. **Dashboard** shows **Totals** (users, personal accounts, team accounts, pending invitations), **Database** (size, warning threshold and the largest tables) and the **Newest users**.
3. Under **Staff tools**: **Manage announcements**, **Users**, **Audit log**, **Configuration** and **Jobs**.

When the database is at or above the warning threshold, the dashboard says so (see [[Operations|Operations]]).

### Users

1. Choose **Users** (`/staff/users`). Every user is listed newest first, including deleted ones, marked **Staff** or **Deleted** where it applies.
2. Type into **Email starts with** and choose **Search**; **Clear** resets it.
3. Open a user to see **Details** (created, email confirmed, two-factor, staff, active sessions, active API tokens) and their **Accounts**.

The directory is read-only: staff can't edit users from here.

### Impersonation

Impersonation lets staff see exactly what a user sees, to reproduce a support problem.

1. Open a user and, under **Impersonate**, choose **Impersonate customer@example.com** (the button names the user).
2. Confirm your own password.
3. Expect *"You are now signed in as …"* and a banner on every page: *"You are signed in as … (staff: …)"* with the time it ends.
4. Choose **Stop** in the banner to return. Expect *"You stopped impersonating …"*.

Rules:

- It lasts at most **30 minutes**, then ends automatically.
- **Sensitive settings stay unavailable**: anything behind sudo mode (2FA, API tokens, connected accounts, signing out sessions, deleting the account, ownership transfer, billing checkout and portal) is refused with *"That isn't available while you're impersonating a user."*
- You can't impersonate yourself, other staff or deleted users.
- Starting and stopping are recorded in the audit log. Attempts are rate limited.

### Audit log

1. Choose **Audit log** (`/staff/audit`).
2. Entries list what staff did, newest first, by whom and from which IP, with details such as the impersonated email.
3. Pick an **Action** (or **All actions**) and choose **Filter**.

Entries can't be changed or deleted.

### Jobs dashboard

1. Choose **Jobs** (`/staff/jobs`). This is the Mission Control dashboard for Solid Queue: queued, scheduled, recurring, failed and finished jobs.
2. You can retry or discard failed jobs. *Retries and discards made here are recorded in the staff audit log.*

### Configuration

1. Choose **Configuration** (`/staff/config`).
2. **Checks** lists each integration as **On** or **Off**: billing, Stripe webhooks, plan prices, the support pack price, GitHub and Google sign-in, email delivery, app host, Solid Queue in Puma and encryption keys. Each **Off** check says which environment variable to set.
3. **Defaults** shows non-secret values such as the app name and support email.

*This page is read-only.* Only names and on/off are shown, never a value. To change a setting, edit the service's environment variables on the host and redeploy.

### Announcements

1. Choose **Manage announcements** (`/staff/announcements`), then **New announcement**.
2. Fill in **Title**, **Kind** (**New**, **Improvement** or **Fix**) and **Body** (plain text; blank lines start a new paragraph).
3. Set **Publish at (UTC)**, or leave it blank to keep a **Draft**. A future time shows **Scheduled for …**.
4. Choose **Save announcement**. Expect *"Announcement saved."*
5. Use **Edit** or **Delete** in the list to change one.

Published announcements appear on **What's New** for every signed-in user (see [[Notifications and What's New|Notifications-and-Whats-New]]).

## Limits

- No in-app way to become staff; grant it from the command line only.
- Users and configuration are read-only.
- Everyone who isn't staff gets a 404, including on `/staff/jobs`.
- The audit log is append-only; old entries are kept.
