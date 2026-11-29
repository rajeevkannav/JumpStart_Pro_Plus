# Notifications and What's New

Two ways the app keeps you informed:

- **Notifications** are about *your* accounts: invitations, role changes and billing. They appear in the bell in the top bar, live, and optionally by email.
- **What's New** is the product changelog: announcements written by staff for everyone.

## What it is for

| Notification | Who gets it |
| :--- | :--- |
| *"… accepted your invitation to join …"* | The person who sent the invitation |
| *"Your role in … is now admin."* (or member) | The member whose role the owner changed |
| *"… is now subscribed to the … plan."* | The owner of the account that subscribed |
| *"A subscription payment for … failed. …"* | The owner of the account whose payment failed |
| *"The database is … MB, at or above the … MB warning threshold. …"* | Staff only (see [[Operations|Operations]]) |

## Try it on the demo

### Trigger and read a notification

The quickest way to see one arrive live uses two browsers (or a normal and a private window):

1. In browser A, sign in, create a team account and invite a second address you control (see [[Accounts and teams|Accounts-and-Teams]]).
2. In browser B, accept the invitation with that address.
3. Watch browser A without reloading: the **Notifications** bell shows an unread count and the new message appears in its menu. Screen readers hear *"New notification: …"*.
4. Open the bell. Choose a message to go to the related page, **Mark all as read**, or **View all notifications**.

You can also change the invitee's role to **Admin** in browser A; browser B then gets *"Your role in … is now admin."*

### The notifications inbox

1. Open [`/notifications`](https://jumpstartproplus-production.up.railway.app/notifications) (or **View all notifications** in the bell).
2. Unread items are marked **Unread**. Choose **Mark as read** on one, or **Mark all as read** at the top.
3. Expect *"Notification marked as read."* or *"All notifications marked as read."*

### Choose which notifications are emailed

1. From the inbox choose **Email settings**, or go to **Sessions** › **Email notifications** ([`/settings/notifications`](https://jumpstartproplus-production.up.railway.app/settings/notifications)).
2. Under **Email me about**, tick or untick **Failed payments**, **Role changes**, **Accepted invitations** and **New subscriptions**.
3. Choose **Save email settings**. Expect *"Email notification settings saved."*

Every notification still appears in the bell and inbox; these switches only control email. Each notification email ends with a **Manage email notifications** link back to this page.

### Read What's New

1. Choose **What's New** in the top bar. A small dot next to it means there are announcements you haven't seen.
2. [`/whats_new`](https://jumpstartproplus-production.up.railway.app/whats_new) lists published announcements, newest first, each tagged **New**, **Improvement** or **Fix**.
3. Visiting the page marks them read, so the dot disappears.

Staff write these announcements; see [[Staff tools|Staff-Tools]].

## Limits

- Notification emails go only to a confirmed email address (see [[Getting started|Getting-Started]]) and only if the deployment delivers email.
- Notifications belong to you alone; anyone else's are "not found".
- The inbox shows your 50 most recent notifications; What's New shows the 50 most recent announcements.
- Read notifications older than 90 days are deleted automatically (see [[Operations|Operations]]).
- Live updates need a working connection; if they drop, reload the page to catch up.
