# Getting started

Create an account on the live demo, confirm your email address and sign in. Every new user gets a **personal account** automatically; see [[Accounts and teams|Accounts-and-Teams]] for team accounts.

## What it is for

Sign-up is email and password, or one click with GitHub or Google when the deployment has them switched on. Email confirmation proves you own the address before the app sends you notification emails.

## Try it on the demo

### Sign up

1. Open <https://jumpstartproplus-production.up.railway.app> and choose **Sign up** in the top bar (or go to [`/registration/new`](https://jumpstartproplus-production.up.railway.app/registration/new)).
2. On **Create your account**, fill in:
   - **Email address**: an address you control, for example `you@example.com`.
   - **Password**: at least 12 characters.
   - **Confirm password**: the same password again.
3. Choose **Create account**.

Expect the flash message *"Welcome! You have signed up successfully. Please check your email to confirm your account."* You are signed in straight away and land in your personal account.

To sign up with GitHub or Google instead, use the **Continue with GitHub** or **Continue with Google** button on the same page. Those buttons appear only when the deployment has that provider configured.

### Confirm your email

1. Until you confirm, a yellow banner at the top of every page says *"Please confirm your email address."*
2. Open the confirmation email and follow its link. It works for 24 hours.
3. Expect *"Your email has been confirmed."* and the banner disappears.

No email? Choose **Resend confirmation email** in the banner. You can resend 3 times every 10 minutes. Expect *"Confirmation email sent."*

### Sign in and out

1. Choose **Sign in** in the top bar (or open [`/session/new`](https://jumpstartproplus-production.up.railway.app/session/new)).
2. Enter your **Email address** and **Password** and choose **Sign in**.
3. If two-factor authentication is on, you are asked to **Enter your authentication code** next (see [[Sign-in and security|Sign-In-and-Security]]).
4. To sign out, choose **Sign out** at the right of the top bar.

## What to expect after signing in

The top bar shows your email address, the **account switcher** (your current account's name), the notification bell, **What's New**, **Sessions** (your security settings) and **Sign out**. The footer links to the **API docs**.

## Limits

- Passwords need at least 12 characters.
- Sign-in allows 10 attempts every 3 minutes; after that you see *"Try again later."*
- A wrong email or password always shows *"Try another email address or password."*, so the page never reveals whether an address is registered.
- An unconfirmed address can use the app, but receives no notification emails until it is confirmed.
- Whether the demo actually delivers email depends on its configuration. If nothing arrives, check your spam folder, then see the [[FAQ|FAQ]].

## Next

- [[Sign-in and security|Sign-In-and-Security]]
- [[Accounts and teams|Accounts-and-Teams]]
