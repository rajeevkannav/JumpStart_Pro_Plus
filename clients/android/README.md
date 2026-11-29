# JumpStart for Android

A [Hotwire Native](https://native.hotwired.dev) Android shell around the JumpStart Pro Plus web app.

- Application id `dev.jumpstartproplus.android`, `minSdk 28` (Android 9+), `compileSdk`/`targetSdk 35`, JDK 17
- Opens `BuildConfig.APP_URL` (default `https://jumpstartproplus-production.up.railway.app`)
- Path configuration: bundled `app/src/main/assets/json/configuration.json`, then the server's
  `/configurations/android_v1.json`. Keep the bundled copy in sync with `app/models/hotwire_native_configuration.rb`.

## Navigation

- Bottom tabs, each its own navigator with its own back stack: Home (`/`), Notifications
  (`/notifications`), Account (`/account`) — see `AppTab` and `MainActivity`.
- Links are routed by `LinkPolicy` (`LinkRouteDecisionHandler`): pages on the app's host stay in the
  WebView; other hosts and paths marked `open_externally` in the path configuration open in Custom
  Tabs; `mailto:`, `tel:`, `sms:`, `geo:` go to the system; anything else (`javascript:`, `file:`,
  `intent:`) is ignored.
- Failed visits (offline, timeout, 5xx) show a native error screen with **Try again**
  (`WebFragment`, `WebBottomSheetFragment`, `ErrorScreen`).

## Build

The Gradle wrapper jar is not committed; use a local Gradle 8.11.1:

```sh
gradle test lint assembleDebug
# Point at another deployment (https only):
gradle assembleDebug -PappUrl=https://staging.example.test
```

The debug APK is written to `app/build/outputs/apk/debug/app-debug.apk`.
