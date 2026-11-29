# Sign-in and security

Everything that keeps your account safe lives under **Sessions** in the top bar ([`/settings/sessions`](https://jumpstartproplus-production.up.railway.app/settings/sessions)). That page lists your signed-in devices and links to two-factor authentication, connected accounts, API tokens, email notifications and account deletion.

## What it is for

- **Password reset** gets you back in when you forget your password.
- **Two-factor authentication (2FA)** asks for a 6-digit code from an authenticator app as well as your password.
- **Recovery codes** let you sign in if you lose your authenticator app.
- **GitHub and Google sign-in** let you sign in without a password.
- **Active sessions** show every device signed in to your account and let you sign any of them out.
- **Sudo mode** asks you to confirm it's you before sensitive changes.
- **Account deletion** closes your account and signs you out everywhere.

## Try it on the demo

### Reset your password

1. Sign out, open **Sign in** and choose **Forgot password?** ([`/passwords/new`](https://jumpstartproplus-production.up.railway.app/passwords/new)).
2. Enter your **Email address** and choose **Email reset instructions**.
3. Expect *"Password reset instructions sent (if user with that email address exists)."* The message is the same for unknown addresses.
4. Open the **Reset your password** email and follow the link to **Update your password**. The link expires in 15 minutes.
5. Enter a **New password** and **Confirm new password**, then choose **Save new password**.
6. Expect *"Password has been reset."* Sign in with the new password.

### Sudo mode: "Confirm it's you"

Turning 2FA on or off, creating or revoking API tokens, disconnecting a GitHub or Google account, signing out another session, deleting your account, deleting a team account, transferring ownership, starting a checkout and opening the billing portal all ask for sudo mode first.

1. Start any of the actions above.
2. On **Confirm your password**, enter your **Password** and choose **Confirm password**. If you signed up with GitHub or Google and have no password, confirm with a connected account instead.
3. Expect *"Password confirmed."* and you continue where you were. You won't be asked again for 15 minutes.

### Turn on two-factor authentication

1. Open **Sessions** in the top bar and choose **Two-factor authentication** under *Sign-in security*.
2. Choose **Set up two-factor authentication** and confirm your password if asked.
3. **1. Scan this QR code** with an authenticator app such as 1Password, Google Authenticator or Authy. Can't scan it? Use the key under *"Can't scan it? Enter this key manually:"*.
4. **2. Enter the 6-digit code** your app shows, then choose **Turn on two-factor authentication**.
5. On **Save your recovery codes**, store the 10 codes somewhere safe. *This is the only time they will be shown.* Choose **I've saved my recovery codes**.
6. Expect *"Two-factor authentication is on."* and **Status: On**.

### Sign in with two-factor or a recovery code

1. Sign out and sign in with your email and password.
2. On **Enter your authentication code**, type the 6-digit code from your app, or one unused recovery code (they look like `abcde-12345`), into **Authentication or recovery code**.
3. Choose **Verify and sign in**. Each recovery code works once.

### Turn off two-factor authentication

1. Go to **Sessions** › **Two-factor authentication**.
2. Under **Turn off two-factor authentication**, enter a current code or a recovery code and choose **Turn off two-factor authentication**.
3. Expect *"Two-factor authentication is off."*

### Connect GitHub or Google

1. Go to **Sessions** › **Connected accounts** ([`/settings/connected_accounts`](https://jumpstartproplus-production.up.railway.app/settings/connected_accounts)).
2. Under **Connect another account**, choose **Connect** next to GitHub or Google and approve the request on the provider's site.
3. You come back to **Connected accounts** with the provider listed. Next time, use **Continue with GitHub** or **Continue with Google** on the sign-in page.
4. To remove one, choose **Disconnect** and confirm it's you. Expect *"GitHub is disconnected."* (or Google).

If the provider is your only way to sign in, the app refuses to disconnect it until you set a password (use **Forgot password?**) or connect another provider. The **Connect** buttons appear only for providers the deployment has configured.

### Manage your sessions

1. Open **Sessions** in the top bar. **Active sessions** lists each signed-in device with its IP address and when it signed in; your current one is marked **This device**.
2. Choose **Sign out** next to another device, or **Sign out of all other sessions**, and confirm your password.
3. Expect *"That session has been signed out."* or *"All other sessions have been signed out."* The other device is signed out on its next request.

### Delete your account

1. Go to **Sessions** and, under **Delete account**, choose **Delete my account** ([`/settings/account/delete`](https://jumpstartproplus-production.up.railway.app/settings/account/delete)).
2. Confirm your password if asked.
3. In **Type DELETE to confirm**, type `DELETE` and choose **Delete my account**.
4. Expect *"Your account has been deleted."* on the sign-in page.

What happens: every session is signed out, connected GitHub/Google accounts are removed, your API tokens are revoked and your email address is freed so it can sign up again. After 30 days the remaining record is anonymised (see [[Operations|Operations]]). *This cannot be undone from the app.*

## Limits

- Password reset: 5 requests every 15 minutes; the emailed link expires after 15 minutes.
- Sudo mode lasts 15 minutes.
- Two-factor sign-in: 10 attempts every 5 minutes, then *"Too many attempts. Wait a few minutes and try again."* The second step also times out if you wait too long (*"Your sign-in timed out. Please sign in again."*).
- Turning 2FA on/off and disconnecting providers: 10 attempts every 3 minutes. Deleting your account: 5 attempts every 15 minutes.
- Recovery codes are shown once. If you lose both your authenticator and your codes, there is no self-service way back in on the demo.
- Staff impersonating you can never confirm sudo, so they can never change these settings (see [[Staff tools|Staff-Tools]]).
