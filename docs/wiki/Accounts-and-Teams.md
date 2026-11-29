# Accounts and teams

Everything you do in JumpStart Pro Plus happens inside an **account**. You always have a **personal account**, and you can create or join **team accounts** to work with other people.

## What it is for

- **Personal account:** created for you at sign-up. It is just for you: it can't be shared, invited into, transferred or deleted.
- **Team account (shown as "Shared"):** a workspace for a team or organisation, with members in three roles:

| Role | Can do |
| :--- | :--- |
| **Owner** | Everything: edit or delete the account, billing, invite and remove members, change roles, transfer ownership. Each team account has exactly one owner. |
| **Admin** | Invite people, revoke invitations and remove members. |
| **Member** | See the account and its members, and leave it. |

Data in one account is never visible from another: the app answers "not found" rather than revealing that another account's records exist.

## Try it on the demo

### See your accounts and switch between them

1. Sign in. The top bar shows the **account switcher**, labelled with your current account's name.
2. Open it. Under **Switch account** you see every account you belong to, marked **Personal** or **Team**; your current one is marked **Current**.
3. Choose another account to switch. Expect *"Switched to …"*.
4. The switcher also links to **New team account**, **Account** (the current account), **Billing** (owners, when billing is on) and **Accounts** (the full list at [`/accounts`](https://jumpstartproplus-production.up.railway.app/accounts)).

On **Your accounts** you can also choose **Switch** next to any account, or open an account and choose **Switch to this account**.

### Create a team account

1. Open the account switcher and choose **New team account** (or [`/accounts/new`](https://jumpstartproplus-production.up.railway.app/accounts/new)).
2. Enter an **Account name** and choose **Create team account**.
3. Expect *"Team account created. You're now working in …"*. You are its owner and already switched to it.

To rename it later: **Account** › **Edit account** › change the name › **Save changes**.

### Invite someone

1. While working in a team account, open **Account** and choose **Invite members** (or go to [`/account/invitations`](https://jumpstartproplus-production.up.railway.app/account/invitations)).
2. Choose **Invite a member**, enter their **Email address** (for example `teammate@example.com`) and choose **Send invitation**.
3. Expect *"Invitation sent to teammate@example.com."* The invitation is listed as **Pending** with who sent it and when it expires.
4. To cancel it, choose **Revoke**. Expect *"Invitation to … revoked."*

New members always join with the **Member** role.

### Accept an invitation

1. The invitee opens the **Accept invitation** link in the email.
2. On **Join …**, they choose **Sign in**, or **Sign up** with the invited email address. They come straight back to accept.
3. Expect *"Welcome to …. You're now working in this account."* The inviter gets an in-app notification (see [[Notifications and What's New|Notifications-and-Whats-New]]).

Signed in with a different address? The page says **This invitation is for someone else**; sign out and use the invited address. An expired, revoked or already used link shows **This invitation can't be used**.

### Change roles and remove members

1. In a team account, open **Account** › **Manage members** ([`/account/members`](https://jumpstartproplus-production.up.railway.app/account/members)).
2. As the owner, pick **Member** or **Admin** in the **Role** list next to someone and choose **Change role**. Expect *"… is now an admin."* (or member). They are notified.
3. As the owner or an admin, choose **Remove** next to a member and confirm. Expect *"Removed … from …."*
4. As an admin or member, scroll to **Leave account** and choose **Leave this account**. You switch back to your personal account.

### Transfer ownership

1. As the owner, open **Manage members** and choose **Transfer ownership**.
2. Confirm your password if asked.
3. Pick the **New owner** from **Choose a member** and choose **Transfer ownership**, then confirm.
4. Expect *"… now owns …. You're a member."*

If you are the only person in the account, the page asks you to invite a member first.

### Delete a team account

1. As the owner, open the account and scroll to **Delete account**.
2. Choose **Delete this account**, confirm your password if asked, and confirm the prompt.
3. Expect *"Account deleted."* Every membership in it is removed. *This cannot be undone.*

## Limits

- You can own up to 10 team accounts.
- Personal accounts can't invite members, be transferred or be deleted.
- Invitation links work once and expire after 7 days. Sending is rate limited (*"You've sent a lot of invitations. Try again later."*).
- The owner can't leave or be removed, and the owner's role can't be changed: transfer ownership first.
- Only an existing member can become the owner. Ownership transfer is limited to 10 attempts every 15 minutes.
- Billing belongs to the account, not the person; see [[Billing|Billing]].
