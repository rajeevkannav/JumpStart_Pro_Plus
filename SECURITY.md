# Security Policy

## Supported versions

Only the `main` branch is supported. Fixes land on `main` and are deployed from there.

## Reporting a vulnerability

Please report vulnerabilities privately through GitHub's **private vulnerability reporting**: open the repository's **Security** tab and choose **Report a vulnerability**. Do not open a public issue, pull request or discussion.

Include what you found, the steps to reproduce it, and the impact you expect. We aim to acknowledge reports within a few days and will keep you updated until a fix is released.

## Scope

In scope:

- The application code in this repository (Rails app, JSON API, Hotwire Native path configuration)
- The Android app in `clients/android`
- The live demo at <https://jumpstartproplus-production.up.railway.app>, for issues such as access to another account's data, authentication or sudo-mode bypass, cross-site scripting, injection, or leaked secrets

Out of scope:

- Denial of service, load testing, or automated scanning that degrades the demo for others
- Social engineering, physical attacks, or attacks on Railway, Neon, Stripe, Resend, GitHub or Google infrastructure
- Vulnerabilities in third-party dependencies with no demonstrated impact on this app (report those upstream)

Please test only with accounts you create, and do not access or change data that is not yours.

## Payments on the live demo

The live demo uses **Stripe test mode only**. Live Stripe keys are refused by the app, no real cards are charged, and no real payment data is stored. Use Stripe's published test card numbers.
