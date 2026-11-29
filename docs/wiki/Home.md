# JumpStart Pro Plus wiki

JumpStart Pro Plus is an open-source, multi-tenant SaaS starter on Rails 8.1 and Hotwire. This wiki is a guided tour of every feature on the live demo: what each one is for, how to try it step by step, what to expect and where its limits are.

Built and verified, issue by issue, by [ProductionLine (`mogra`)](https://github.com/rajeevkannav/ProductionLine).

**Live demo:** <https://jumpstartproplus-production.up.railway.app>

The demo runs on a free plan that sleeps when idle, so the first page after a quiet spell can take a few seconds to load. Billing uses Stripe test mode only: nothing is ever charged.

## Start here

1. [[Getting started|Getting-Started]]: sign up, confirm your email and sign in.
2. [[Sign-in and security|Sign-In-and-Security]]: password reset, two-factor authentication, GitHub and Google sign-in, sessions, sudo mode and deleting your account.
3. [[Accounts and teams|Accounts-and-Teams]]: personal and team accounts, switching, invitations, roles and ownership transfer.

## Feature guides

- [[Getting started|Getting-Started]]: creating an account, email confirmation, signing in and out.
- [[Sign-in and security|Sign-In-and-Security]]: password reset, two-factor and recovery codes, GitHub/Google sign-in, active sessions, sudo mode, account deletion.
- [[Accounts and teams|Accounts-and-Teams]]: personal vs team accounts, the account switcher, invitations, roles, removing members, transferring ownership.
- [[Billing|Billing]]: plans, Stripe test-mode checkout, billing portal, support pack, PDF receipts.
- [[Notifications and What's New|Notifications-and-Whats-New]]: the notification bell, the inbox, email preferences, product announcements.
- [[API|API]]: personal API tokens, calling the JSON API with `curl`, revoking tokens.
- [[Android app|Android-App]]: getting the debug APK, installing it, tabs and the offline screen.
- [[Staff tools|Staff-Tools]]: dashboard, users, audit log, impersonation, jobs, configuration, announcements (staff only).
- [[Operations|Operations]]: retention cleanup, database-size watchdog, demo seeds, backups.
- [[Accessibility and languages|Accessibility-and-Languages]]: WCAG 2.2 AA, keyboard and screen-reader support, 320px reflow, locale files.
- [[FAQ|FAQ]]: common questions about the demo.

## Ground rules for the demo

- Use a throwaway address you control. Examples in this wiki use `you@example.com`; replace it with your own.
- Never paste a real card number. Use Stripe's public test card `4242 4242 4242 4242` (see [[Billing|Billing]]).
- Demo data is pruned on a schedule (see [[Operations|Operations]]), so do not keep anything important there.
- Running your own copy? The [README](https://github.com/rajeevkannav/JumpStart_Pro_Plus#readme) covers local setup and deployment.

## Credits

Built and verified, issue by issue, by [ProductionLine (`mogra`)](https://github.com/rajeevkannav/ProductionLine).
