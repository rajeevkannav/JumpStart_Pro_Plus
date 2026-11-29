# Accessibility and languages

JumpStart Pro Plus aims to meet **WCAG 2.2 level AA** on every page, and keeps all of its interface text in locale files so it can be translated.

## What it is for

- People using a keyboard, screen reader, screen magnifier, high-contrast mode or a small phone can use every feature.
- Accessibility is checked by automated tests on every change, not only by review.
- All user-facing text lives in `config/locales/*.yml`, ready for another language.

## What is built in

- **Keyboard:** every control is a native link, button or form field, with a visible focus outline. The account switcher is a native disclosure you can open with Enter or Space.
- **Screen readers:** one main landmark per page, labelled navigation, labelled form fields, error summaries at the top of forms, and hidden text where a visible label is short (for example **Revoke** is read as "Revoke *token name*").
- **Live updates:** new notifications are announced politely (*"New notification: …"*); see [[Notifications and What's New|Notifications-and-Whats-New]].
- **Reflow:** every page works at 320 CSS pixels wide (the same as 1280px at 400% zoom) with no horizontal scrolling.
- **Target size:** buttons and links are at least 24 by 24 pixels, and most are 44 pixels tall.
- **Contrast:** text meets at least 4.5:1 against its background. The design is light mode only.
- **Preferences:** the app respects Windows high-contrast (forced colors) mode.

## Try it on the demo

### Keyboard only

1. Open <https://jumpstartproplus-production.up.railway.app/session/new> and put the mouse away.
2. Press **Tab** to move through **Email address**, **Password**, **Forgot password?** and **Sign in**; every focused control has a visible outline.
3. Sign in, then Tab to the account switcher in the top bar and press **Enter** to open it. Tab through your accounts and press **Enter** to switch.
4. Expect to reach every action on the page, including **Sign out**, without a mouse.

### Zoom and small screens

1. Zoom the browser to **400%** (or narrow the window to about 320 pixels).
2. Visit **Sessions**, **Account** › **Manage members** and **Billing**.
3. Expect the top bar to wrap, forms to stack in one column and no sideways scrolling.

### Screen reader

1. Turn on VoiceOver, NVDA, TalkBack or Narrator.
2. Open [`/settings/api_tokens`](https://jumpstartproplus-production.up.railway.app/settings/api_tokens) and list headings or landmarks.
3. Submit a form with an error (for example sign up with a short password). Expect the error summary at the top, linked to the field.

## How it is tested

Automated Playwright tests open every core page signed out, signed in and as staff, at 1280px and 320px, and fail on:

- any axe violation of WCAG 2.0, 2.1 or 2.2 A/AA rules (no rule is disabled and no page is skipped);
- any horizontal overflow.

Pages covered include home, sign in, sign up, password reset, the API docs, account, accounts, members, invitations, billing, notifications, What's New, every settings page and every staff page. Developers run them with `yarn test:e2e`.

## Languages

The app ships in **English** only today. Every string a user sees, including flash messages, emails, notification text and the PDF receipt, is read from locale files rather than written in the code:

| File | Covers |
| :--- | :--- |
| `config/locales/en.yml` | App shell, sign-in, sign-up, passwords, settings |
| `config/locales/accounts.en.yml` | Accounts, members, invitations, billing, receipts |
| `config/locales/notifications.en.yml` | Notifications, email preferences, What's New |
| `config/locales/staff.en.yml` | Staff tools |
| `config/locales/pages.en.yml` | Home page and API reference |
| `config/locales/mailers.en.yml` | Email subjects and bodies |
| `config/locales/models.en.yml` | Model names and validation messages |

To add a language, copy each file with the new locale code (for example `accounts.fr.yml` with `fr:` at the top), translate the values and add the locale to `config.i18n.available_locales`. A missing key fails the test suite, so a typo can't ship.

## Limits

- English only; there is no language switcher yet.
- Light mode only.
- Stripe's embedded checkout and billing portal are Stripe's own pages and follow Stripe's accessibility, not this app's tests.
- Automated checks catch many but not all problems. Report anything you can't do with your assistive technology as an issue on the repository.
