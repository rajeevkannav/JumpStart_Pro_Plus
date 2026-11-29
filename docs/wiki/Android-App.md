# Android app

**JumpStart for Android** is a Hotwire Native app: a native shell with bottom tabs around the same web pages you use in the browser. It opens the live demo by default. Only a **debug** build exists; it is not on Google Play.

## What it is for

- Use the app on a phone with native navigation: bottom tabs, a native title bar and back stack, and a native error screen when you're offline.
- Pages look the same as on the web, minus the web top bar and footer (the app shows its own).
- Links to other websites open in an in-app browser tab; email, phone and map links go to the matching Android app.

## Try it on the demo

### Get the debug APK

Every change to the app is built in the repository's GitHub Actions, and the debug APK is attached to the run.

1. Open the repository's [Actions](https://github.com/rajeevkannav/JumpStart_Pro_Plus/actions) tab (you need to be signed in to GitHub to download artifacts).
2. Choose a recent successful run on `main`.
3. Scroll to **Artifacts** on the run's summary page and download the Android debug APK artifact. It is a `.zip`; unzip it to get `app-debug.apk`.

Artifacts expire after the retention period GitHub sets for the repository. If none is available, build the APK yourself (JDK 17 and Gradle 8.11.1):

```sh
cd clients/android
gradle assembleDebug
# APK: clients/android/app/build/outputs/apk/debug/app-debug.apk
```

### Install it

The app needs Android 9 or newer.

1. Copy `app-debug.apk` to the phone, or download it there directly.
2. Open it. Android asks you to allow installs from that source (your browser or file manager); allow it for this install.
3. Choose **Install**, then **Open**. The app is called **JumpStart**.

With a computer and USB debugging on, `adb install app-debug.apk` does the same.

Because it is a debug build signed with a debug key, Play Protect may warn you. Only install an APK you downloaded from this repository's own Actions runs.

### Use the tabs

1. The app opens on **Home**. Sign in or sign up as on the web (see [[Getting started|Getting-Started]]).
2. The bottom bar has three tabs, each with its own back stack:
   - **Home**: the home page (`/`).
   - **Notifications**: your inbox (`/notifications`; see [[Notifications and What's New|Notifications-and-Whats-New]]).
   - **Account**: your current account (`/account`; see [[Accounts and teams|Accounts-and-Teams]]).
3. Tap through pages: each one is pushed onto the tab's stack, and Android's back gesture goes back.

Signing in through the app also works over the API: the token it gets is listed under **Sessions** › **API tokens**, named after the device, where you can revoke it (see [[API|API]]).

### See the offline screen

1. With the app open, turn on airplane mode.
2. Tap a link or switch tabs.
3. Expect a native screen titled **You're offline**. If the server fails or times out instead, it says **We couldn't load this page**.
4. Turn airplane mode off and tap **Try again**.

## Limits

- Debug builds only; there is no Play Store listing and no iOS download.
- The app loads pages from the server, so it needs a connection (no offline data).
- The demo sleeps when idle, so the first screen can take a few seconds.
- A build can point at another deployment with `gradle assembleDebug -PappUrl=https://your-app.example` (https only).
