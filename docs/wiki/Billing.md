# Billing

Each account has a plan. Owners subscribe to a paid plan, manage the subscription in Stripe's billing portal, buy a one-time support pack and download PDF receipts.

> **Test mode only.** The demo uses Stripe test mode. No real card is ever charged, and the app refuses live Stripe keys. Use Stripe's public test card below; never enter a real card number.

## What it is for

- **Plans:** Free, Pro monthly ($19 / month) and Pro yearly ($190 / year, two months free). Every account starts on Free.
- **Checkout:** Stripe Embedded Checkout inside the app, for a subscription or a support pack.
- **Billing portal:** Stripe's hosted page to update the card, download invoices or cancel.
- **Support pack:** a one-time payment for priority help. It is not a subscription and never renews.
- **Receipts:** a PDF receipt for every successful payment, also emailed to the account owner.

Billing belongs to an **account**, not a person, and only its **owner** can see or change it. Bills go to the owner's email address.

## Try it on the demo

### Open billing

1. Sign in and switch to the account you own that you want to bill (your personal account or a team account you own).
2. Open the account switcher and choose **Billing**, or go to **Account** › **Billing**.
3. The **Billing** page shows the **Current plan** (**Price** and **Renewal**), **Plans**, the support pack, **Invoices** and **Receipts**.

If you don't see **Billing**, you aren't the owner of the current account (or billing is switched off on this deployment).

### Subscribe with the test card

1. Under **Plans**, choose **Choose Pro monthly** (or **Choose Pro yearly**).
2. Confirm your password if asked (sudo mode).
3. On **Subscribe to Pro monthly**, wait for *Payment details* to load, then enter:
   - Card number: `4242 4242 4242 4242`
   - Expiry: any future date, for example `12 / 34`
   - CVC: any 3 digits, for example `123`
   - Name, email and postcode: any test values, for example `you@example.com`
4. Submit the payment in the Stripe form.
5. You return to the app. Expect *"Thanks! … is now on the Pro monthly plan."* The plan card shows **Your current plan**, and the owner gets a *"… is now subscribed to the Pro monthly plan."* notification.

If Stripe hasn't confirmed yet, you see *"We couldn't confirm that checkout. If you paid, your plan will update shortly."* Reload **Billing** after a few seconds.

### Manage or cancel in the billing portal

1. On **Billing**, under **Manage billing**, choose **Open billing portal**.
2. Confirm your password if asked. Stripe's test-mode portal opens.
3. Update the card, view invoices or cancel the subscription, then return to the app.
4. A cancelled subscription shows *"Cancels on …"* under **Renewal**; afterwards the account moves back to **Free**.

### Buy a support pack

1. On **Billing**, choose **Buy a support pack**.
2. Confirm your password if asked and pay with `4242 4242 4242 4242` as above.
3. Expect *"Thanks! Your support pack is paid. Download the receipt below; it is also emailed to …"*

### Download a receipt

1. On **Billing**, scroll to **Receipts**.
2. Choose **Download receipt (PDF)** next to a payment.
3. The PDF shows the receipt number, date paid, card brand and last four digits, description and amount, and says *"Stripe test mode: no real card was charged."*

**Invoices** links each subscription payment to Stripe's hosted invoice (**View invoice** opens a new tab).

## What to expect

- Plan changes arrive through Stripe webhooks, so the page can take a few seconds to reflect a payment.
- To try a failed payment, use one of Stripe's documented test cards for declines in the billing portal. The **Billing** page then shows **Payment failed**, and the owner gets a notification. Stripe retries; if every retry fails, the subscription ends and the account returns to Free.

## Limits

- An account can have only one subscription at a time; other paid plans show **Already subscribed**.
- Only the owner sees billing; everyone else gets "not found".
- Starting a checkout or a support pack: 10 attempts every 10 minutes per user.
- The list shows up to 24 recent invoices.
- A paid plan without a configured Stripe price is hidden; if billing isn't configured at all, every billing page returns 404.
- Nothing is ever charged: test mode only.
