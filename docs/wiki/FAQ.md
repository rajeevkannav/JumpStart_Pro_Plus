# FAQ

### Is the demo free? Will I be charged?

Yes, it's free, and no, you will never be charged. Billing runs in Stripe **test mode** and the app refuses live Stripe keys. Pay with Stripe's public test card `4242 4242 4242 4242`, any future expiry and any CVC. Never enter a real card. See [[Billing|Billing]].

### Why is the first page slow?

The demo runs on a free plan that sleeps when nobody is using it. The first request wakes it up, which can take a few seconds. After that it's quick.

### I didn't get the confirmation (or reset) email.

Check your spam folder first. You can resend the confirmation from the yellow banner (**Resend confirmation email**, 3 times every 10 minutes). Email delivery depends on how the deployment is configured; if it's switched off, no email is sent at all. You can still use the app without confirming, but you won't get notification emails. See [[Getting started|Getting-Started]].

### What should I use as my email address?

An address you control. Don't sign up with someone else's address. Examples in this wiki use `you@example.com`.

### Can other people see my data?

Only people you invite into a team account see that account and its members. Your personal account is yours alone. Every account's data is isolated: asking for another account's records answers "not found". Demo operators (staff) can see the user directory and can impersonate a user for up to 30 minutes to help with support, which is recorded in an audit log. See [[Staff tools|Staff-Tools]].

### I lost my authenticator app.

Sign in with one of your recovery codes in the **Authentication or recovery code** field. Each code works once. Then turn two-factor off and on again to get a new set. See [[Sign-in and security|Sign-In-and-Security]].

### Why am I asked for my password again?

That's sudo mode. Sensitive actions (2FA, API tokens, deleting your account, ownership transfer, checkout) need a recent password check. After you confirm, you won't be asked again for 15 minutes.

### How do I leave a team, or get rid of one?

Members and admins: **Account** › **Manage members** › **Leave this account**. Owners: transfer ownership first, or delete the team from its account page (**Delete this account**). See [[Accounts and teams|Accounts-and-Teams]].

### How do I delete my account?

**Sessions** › **Delete my account**, confirm your password and type `DELETE`. Your sessions end, tokens are revoked and your email address is freed straight away; the rest is anonymised after 30 days.

### Where are the API docs?

At [`/docs/api`](https://jumpstartproplus-production.up.railway.app/docs/api), linked as **API docs** in the footer. For a walkthrough with `curl`, see [[API|API]].

### Is there an iPhone app?

Not as a download. The server already serves the iOS path configuration, but only the Android debug build is published. See [[Android app|Android-App]].

### Why can't I open `/staff`?

Staff pages answer "not found" to everyone who isn't staff, and staff can only be granted by the operator from the command line.

### My data disappeared.

The demo prunes old data: expired invitations, old revoked tokens and old read notifications (see [[Operations|Operations]]). The demo may also be reset. Don't keep anything important there.

### Can I run my own copy?

Yes, it's open source under the MIT licence. The [README](https://github.com/rajeevkannav/JumpStart_Pro_Plus#readme) covers local setup and deploying to Railway with a Neon database.

### How do I report a security problem?

Please don't open a public issue. Follow [SECURITY.md](https://github.com/rajeevkannav/JumpStart_Pro_Plus/blob/main/SECURITY.md).
