# ReelCount

A privacy-first Android app that counts how many short-form videos you scroll
through — Instagram Reels, YouTube Shorts, Facebook Reels and Snapchat Spotlight —
and optionally blocks access when you hit a daily limit.

No analytics. No ads. No tracking. GPL-3.0. The only network use is the in-app
update check against GitHub; counts never leave the phone.

Flutter UI over the Kotlin counting core. Same app id (`com.reelcount`) and
same Room database as the earlier React Native build.

**Website:** https://amanjangrawork-lab.github.io/reelcount/  
**Download:** [latest release](https://github.com/amanjangrawork-lab/reelcount/releases/latest)  
**Source:** https://github.com/amanjangrawork-lab/reelcount

## Install on your phone

ReelCount is not on Google Play. You install it from the GitHub release.

1. Open the [latest release](https://github.com/amanjangrawork-lab/reelcount/releases/latest)
   and download `app-arm64-v8a-release.apk` for most phones, or
   `app-armeabi-v7a-release.apk` for an older 32-bit phone. Each APK carries
   only the code for that CPU type, so it is about 14-16 MB instead of 46 MB.
2. Open the file on your phone. Allow "install unknown apps" when Android asks.
3. On Android 13+, Android may block the Accessibility switch for sideloaded
   apps. Open **Settings -> Apps -> ReelCount -> three-dot menu -> Allow
   restricted settings**, then enable the service again.
4. Open ReelCount, read the consent screen and turn on the Accessibility
   Service.
5. Updates: when the repository has a newer release, an Update button appears
   on the Today tab. Tap it to download the update inside the app, then confirm
   Android's install dialog. If Android asks, allow "Install unknown apps" for
   ReelCount once and tap Update again.

Needs Android 10 or newer on an arm64 or armv7 phone. The `v0.2.4` APKs are
development builds signed with the debug key. Uninstall an older ReelCount build
before you install it. `BUILD_CHECKLIST.md` has more install details.

## Features

- Live counter for today's Reels/Shorts with a brain-state colour
  (green 0–50, yellow 51–100, orange 101–200, red 200+) and a good-day streak.
- Per-app breakdown (Instagram, YouTube, Facebook, Snapchat), with launcher names
  and icons for the apps installed on your phone.
- Daily limit (10–500, step 10) with a quick-edit sheet, automatic Back press and
  a full-screen reminder with five-minute dismissal.
- Optional all-day lock with presets (30 min, 1 h, 4 h, rest of day), live
  countdown and "End lock now".
- Optional draggable floating pill showing the count, tappable for the per-app
  breakdown; position is remembered.
- Home screen widget with today's count.
- 7-day bar chart, 30-day line chart and 30-day per-app donut.
- Persistent notification with today's total and a Stop action.
- First-run consent screen and onboarding with live permission checks
  (accessibility, overlay, notifications).
- In-app update button on the Today tab: when a newer release exists, one tap
  downloads the APK in the app with a progress bar and opens Android's
  installer. No browser is opened.

## Prerequisites

- Flutter 3.50.3 (Dart 3.14.3) and JDK 17.
- Android SDK (platform 36, build-tools 36.0.0); Gradle is provided by the
  Flutter/Android toolchain.
- A physical Android 10+ (API 29) device. Emulators do not have Instagram or
  YouTube installed, so counting can only be verified on a real phone.

## Build

```bash
flutter pub get
flutter build apk --debug
flutter build apk --release --obfuscate --split-debug-info=build/symbols --split-per-abi
```

The release APKs land in `build/app/outputs/flutter-apk/`:
`app-arm64-v8a-release.apk` (most phones), `app-armeabi-v7a-release.apk`
(older 32-bit phones) and `app-x86_64-release.apk` (emulators).
The obfuscation flags strip Dart symbol names; keep `build/symbols` private so
crash traces can be read later.
To sign it with a private keystore, create `android/keystore.properties`
(git-ignored) or set the same values as environment variables:

```properties
storeFile=/absolute/path/to/release.jks
storePassword=...
keyAlias=...
keyPassword=...
```

If no release key is configured, release builds fall back to the debug signing
key so local builds still work. Do not distribute a build signed with the debug
key. To install a release APK:

```bash
adb install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

See `BUILD_CHECKLIST.md` for sideloading steps, on-phone first launch and OEM
quirks.

## Tests and checks

```bash
flutter analyze
dart format --output=none --set-exit-if-changed lib test
flutter test
flutter build apk --debug
flutter build apk --release --obfuscate --split-debug-info=build/symbols --split-per-abi
cd android && ./gradlew :app:testDebugUnitTest
```

Dart tests use `FakeGateway` from `test/support/fake_gateway.dart`, so screens,
charts, models and the consent gate are tested without the platform channel.
Kotlin JVM unit tests cover the six detection rules, limit clamping and the lock
window, blocking policy, per-app JSON encoding, the epoch-day helper, the
tracked-app table, the Room DAO through Robolectric (in-memory database) and
the exported schema. Nothing in either suite requires a device.

CI (`.github/workflows/ci.yml`) runs all of the above plus ktlint 1.2.1, and
checks with `apkanalyzer` that each release APK declares only allowlisted
permissions. `INTERNET` is allowed only for the in-app updater.

## Permissions and why they exist

| Permission | Why |
| --- | --- |
| `BIND_ACCESSIBILITY_SERVICE` (the Accessibility Service) | The only public Android API that reports which screen is showing and which view ids are on it. Used to detect a reel container and to press Back at the limit. |
| `SYSTEM_ALERT_WINDOW` | Optional. Draws the floating counter pill and the limit reminder. |
| `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_SPECIAL_USE` | Keeps the counter and its notification alive while you use other apps. |
| `POST_NOTIFICATIONS` | Shows the "Today: X reels" notification. |
| `RECEIVE_BOOT_COMPLETED` | Restarts the counter after a reboot. |
| `INTERNET` | Used only by the in-app updater: it asks GitHub for the latest release and downloads the APK when you tap Update. Counts are never sent anywhere. |
| `REQUEST_INSTALL_PACKAGES` | Lets the app hand the downloaded update APK to Android's installer. Android still shows its own install dialog. |

**`INTERNET` is used only for app updates.** The app declares no
`ACCESS_NETWORK_STATE`, `AD_ID` or analytics permissions. The debug variant also
has `INTERNET` so Flutter can talk to the development tools; debug builds are
never published. See `PRIVACY.md`.

## How detection works

The accessibility service looks for known reel container view ids
(`reel_player_page_container`, `clips_viewer_view_pager`,
`shorts_player_container`) in the window tree of the four supported apps, then
applies six rules before anything is counted:

1. Zero-sized nodes are rejected.
2. `isVisibleToUser` must be true.
3. The same view id cannot increment twice within 1000 ms.
4. The container must have been visible for at least 2000 ms.
5. Stories (`reel_viewer_*` ids) are never counted.
6. Events are ignored unless the tracked app owns the foreground window.

Only view ids and visibility are read — never text, so passwords, messages and
post content are never captured. Each rule lives in `detect/ReelDetector.kt` and
has a unit test. Counting uses "reel mode": the service enters it when a known
player container appears and counts one reel per swipe, with a 15-second grace
period for short layout gaps.

## Where settings are stored

Room is the authoritative store: `daily_counts` and a single-row `settings`
table in `reelcount.db`, on the device only. Room has no destructive migration
fallback — when the schema version changes, add a `Migration` to `MIGRATIONS` in
`ReelCountDatabase.kt`; the exported schema lives in `android/app/schemas`.

Because the accessibility service must read settings synchronously on every
scroll event, `SettingsRepository` keeps one in-memory snapshot plus a small
app-private `SharedPreferences` cache (`reelcount_settings`), plus
`reelcount_overlay` for the pill position. The cache is plain, not encrypted:
limits and toggles are not secrets, and the files sit inside the app's private
storage. Writes update the snapshot and the cache immediately and mirror to Room
asynchronously; a write generation marker stops an older write from clearing
the pending flag of a newer one. Startup reloads the snapshot from Room, which
stays authoritative.

## Project layout

```
lib/
  main.dart                        entry
  app.dart                         gate: loading -> consent -> onboarding -> tabs
  models/models.dart               immutable data + platform map parsing
  services/reelcount_gateway.dart  interface + native MethodChannel impl
  storage/first_run.dart           consent + onboarding flags
  theme/app_theme.dart             colours, spacing, limit rules, shared widgets
  utils/streak.dart                good-day streak
  screens/                         today, stats, settings, onboarding, shell
  widgets/                         counter card, limit sheet, charts, app icon,
                                   permission card
test/                              unit + widget tests with fake gateway
android/app/src/main/kotlin/com/reelcount/
  MainActivity.kt, ReelCountApp.kt, ReelCountBridge.kt, ReelCountEvents.kt
  service/                         accessibility, foreground service, boot receiver
  detect/                          ReelDetector, BlockPolicy
  ui/                              OverlayManager, ReelBlocker
  update/                          UpdateParser, AppUpdater
  widget/                          ReelCountWidget
  db/                              Room entities, DAOs, database, migrations
  data/                            repositories, settings
  util/                            tracked apps, JSON helpers, time helper
android/app/src/test/              JVM unit tests for the rules and the helpers
```

The native bridge exposes one MethodChannel (`com.reelcount/native`) and one
EventChannel (`com.reelcount/events`); Dart talks to it only through
`ReelCountGateway`.

## Known limitations

- **App UI updates break detection.** Instagram, YouTube, Facebook and Snapchat
  can rename or restructure their view ids at any time. When that happens the
  count silently stops for that app until the ids in
  `util/TrackedApps.VIEW_IDS` (and `CONTRIBUTING.md`) are updated. ReelCount
  cannot detect anything it has no ids for.
- Counting is heuristic: a reel is counted when a recognised container is
  visible for 2 seconds and the view scrolls. Videos watched without a scroll
  event may be undercounted.
- The accessibility service cannot be stopped from inside the app on modern
  Android; the notification's Stop action ends the foreground service, and full
  removal requires switching the service off in Android settings.
- Reels opened from the Instagram/Facebook in-app browser surfaces, or via
  Android's system share sheet previews, may not be recognised.
- Tested against the view ids current at v0.1.1 (2026) and checked on a physical
  Android device during v0.2.1 development. The six anti-false-positive rules
  are covered by JVM unit tests, but the window tree itself can only be
  exercised on a real device: no device automation runs in CI.
- In-app updates need the same signing key as the installed build. A debug-signed
  update installs over a debug-signed build, but not over a build signed with a
  release key. Android always shows its own install dialog, and asks once for
  the "Install unknown apps" permission.
- No in-app screenshots yet; the website uses a layout illustration.
- Release builds fall back to debug signing when no private keystore is
  configured. The `v0.2.4` GitHub release is such a build: use it for testing,
  and uninstall older builds before installing. Set up
  `android/keystore.properties` before a production release.
- The development signing key used in earlier builds was published in Git history
  with a known password. Treat it as compromised and never use it for a release.

## Docs

- `docs/index.html` — the public website, served by GitHub Pages from `docs/`.
- `BUILD_CHECKLIST.md` — manual build, sideloading and first-launch steps.
- `CHANGELOG.md` — release history.
- `CONTRIBUTING.md` — how to add a tracked app and run local checks.
- `PRIVACY.md` — what the app can see, stores and sends.
- `docs/DESIGN.md`, `docs/PLAN.md`, `docs/DECISIONS.md` — design and history.

## License

ReelCount is free software: you can redistribute it and/or modify it under the
terms of the GNU General Public License as published by the Free Software
Foundation, either version 3 of the License, or (at your option) any later
version.

ReelCount is distributed in the hope that it will be useful, but WITHOUT ANY
WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A
PARTICULAR PURPOSE. See the GNU General Public License for more details.

The full text is in [LICENSE](LICENSE). Copyright (C) 2026 ReelCount
contributors.
