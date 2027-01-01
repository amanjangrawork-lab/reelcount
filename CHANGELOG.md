# Changelog

All notable changes to ReelCount are documented here. This project follows
[Semantic Versioning](https://semver.org/). Versions `0.1.x` are the React
Native app; `0.2.x` and later are the Flutter app (same app id, same signature,
same Room database).

## [0.2.4] - 2027-01-01

In-app updates. Counting rules are unchanged.

### Added

- Update button on the Today tab. The app checks the latest GitHub release
  when the tab opens and when you pull to refresh. When a newer version exists,
  a card shows "Update available · vX" with an "Update to vX" button. The
  button downloads the APK inside the app with a progress bar, then opens
  Android's installer. No browser opens. Android asks once for "Install unknown
  apps" if that is not allowed yet, and always shows its own install dialog at
  the end.
- `UpdateParser` with JVM unit tests: version compare, APK choice per CPU type,
  draft and prerelease rejection, and a download URL allowlist.
- Downloads go to a `.part` file first and are moved into place only after the
  size matches the release asset.

### Changed

- The release now declares `INTERNET` (used only for the update check and APK
  download) and `REQUEST_INSTALL_PACKAGES` (for Android's installer). No other
  network permission, no analytics and no ads. Counts are never sent anywhere.
- Privacy text in the app, README, PRIVACY.md and the website updated to match.
- CI checks the release APK permission list against an allowlist instead of
  requiring no `INTERNET` permission.
- Version bumped to `0.2.4+8`.

## [0.2.3] - 2027-01-01

App icon and smaller downloads. Counting rules are unchanged.

### Added

- Real launcher icon: a green rounded square with the white three-bar mark from
  the website. Android 8+ gets an adaptive icon with separate background,
  foreground and monochrome layers, so themed-icon launchers tint it too.

### Changed

- Release builds now produce one APK per phone CPU type with `--split-per-abi`:
  `app-arm64-v8a-release.apk` (15.8 MB), `app-armeabi-v7a-release.apk`
  (13.3 MB) and `app-x86_64-release.apk` (17.0 MB). Before, one APK carried all
  three copies of the Flutter engine (45.8 MB).
- CI builds the split release APKs and checks each one for the missing `INTERNET`
  permission.
- Version bumped to `0.2.3+7`.

## [0.2.2] - 2026-12-31

Accessibility, reliability, test and CI pass. Counting rules are unchanged.

### Fixed

- Raised text and button contrast to WCAG AA. Darkened accent, danger,
  brain-state and chart colours.
- Added screen-reader labels to all charts and the floating counter pill. The
  pill and lock preset chips now have 48 dp touch targets. The overlay pill is
  focusable and can be toggled with TalkBack.
- The consent text now matches reality: uninstalling the app deletes all data.
- Hidden Today and Stats tabs no longer reload on every counted reel.
- The foreground service no longer blocks the main thread while it enters the
  foreground state.
- Settings writes use a generation marker, so an older write cannot clear the
  pending flag of a newer one. Accessibility and blocker throttle checks are now
  atomic.
- Overlay pill reloads are throttled to one per second on window changes.

### Added

- `FLAG_SECURE` hides counts from screenshots and the recent-apps preview.
- Consent stores an acceptance timestamp and the consent text version.
- Room DAO tests run on the JVM with Robolectric (in-memory database), plus a
  test for the exported schema and a UI smoke test on a small screen.
- CI pins every GitHub Action by commit SHA, verifies the ktlint download
  checksum, checks `dart format`, and builds the obfuscated release APK with
  debug symbols kept as an artifact.

### Changed

- Version bumped to `0.2.2+6`.
- Dart code formatted with `dart format`; Kotlin code checked with ktlint 1.2.1.

## [0.2.1] - 2026-12-28

Parity and device-verification pass for the Flutter app. Counting behaviour is
unchanged apart from two device fixes.

### Fixed

- Added the four tracked packages to `<queries>` in the Android manifest. On
  Android 11+ the native bridge could not see their launcher labels or icons,
  so the Settings "Apps to count" list appeared empty.
- System window-state events (notifications, toasts, IME, the blocker overlay)
  no longer take foreground ownership away from a tracked app. The accessibility
  service now checks the active window before clearing the package, so the
  floating counter pill stays visible while scrolling Reels or Shorts.

### Added

- GitHub Actions CI: `flutter analyze`, `flutter test`, ktlint 1.2.1, Kotlin JVM
  unit tests, debug and release APK builds, an `apkanalyzer` check that the
  release APK declares no `INTERNET` permission, and APK/Room-schema artifacts.
- `BUILD_CHECKLIST.md`, `CONTRIBUTING.md` and `PRIVACY.md` carried over from v1
  and updated for the Flutter layout.

### Changed

- Formatted all Kotlin sources with ktlint 1.2.1 (no behaviour change).

## [0.2.0] - 2026-12-26

Clean Flutter rebuild of the UI over the existing Kotlin core. Same app id
(`com.reelcount`), same side-load signing key and same Room schema, so installs
over `0.1.2` keep counts and settings.

### Added

- `ReelCountGateway` interface with `NativeReelCountGateway` (MethodChannel +
  EventChannel) and `FakeGateway` for widget tests.
- Strict Dart analyzer settings (strict casts, inference and raw types), 10 Dart
  test files covering models, theme, streak, gateway, charts and every screen.
- Today, Stats and Settings tabs with consent gate and onboarding; notifications
  permission step, lifecycle refresh, good-day streak, quick limit sheet, live
  lock countdown and "End lock now", installed-app icons from the native bridge,
  permissions card and snackbars.
- Home screen widget, reel-mode counting and 15-second reel grace period in the
  Kotlin core, plus `Mutex` around Room writes and explicit Room migrations.

### Security

- Removed `fallbackToDestructiveMigration()`; missing migrations now fail instead
  of wiping counts and settings. Room schema is exported to `android/app/schemas`.
- Release builds still declare no `INTERNET`, `ACCESS_NETWORK_STATE` or `AD_ID`
  permission, with `allowBackup` disabled.

## [0.1.2] - 2026-11-18

Security and installability pass, plus four blocking bugs. Counting behaviour is
unchanged.

### Fixed

- The full-screen reminder was tied to the floating-pill switch. Turning the pill
  off silently disabled the only visible part of blocking. The reminder is now
  shown whenever a block is active.
- After a process restart (reboot, or Android reclaiming memory) the blocker read
  its total from memory, which starts at zero, so a limit that was already
  reached was ignored until the next reel was counted. The total is now read from
  the database, cached for five seconds.
- An all-day lock could be skipped with the five-minute dismissal, which defeated
  the point of a lock. Locks are not dismissable; the limit still is.
- A settings change whose Room write failed was reverted on the next launch,
  because the stale database row overwrote the cache. The pending write is now
  retried before the snapshot is reloaded.

### Security

- The boot receiver is no longer exported; the broadcasts it listens for are
  system-only.
- The accessibility service no longer requests `flagRetrieveInteractiveWindows`,
  narrowing what it can see to the active window.
- Release builds refuse cleartext HTTP (the platform default at targetSdk 34);
  only the debug variant opts in, because Metro is served over plain HTTP.
- Blocking rules moved to `detect/BlockPolicy.kt` as pure functions with unit
  tests.

### Changed

- Release builds sign with a private keystore configured in
  `android/keystore.properties` (git-ignored) or the `storeFile`,
  `storePassword`, `keyAlias` and `keyPassword` environment variables. The
  formerly committed development key was removed, so nobody can sign an update
  with it. Without a configured key, release falls back to debug signing.
- Builds ship only `arm64-v8a` and `armeabi-v7a`, halving the APK download; the
  x86 emulator ABIs were dead weight on a phone.

## [0.1.1] - 2026-11-18

Correctness and pruning pass. No new features; the counting behaviour is
unchanged apart from the fixes below.

### Fixed

- The persistent notification kept its tap target and its Stop action after a
  count update. Previously both were silently dropped by a second, separate
  notification builder.
- The foreground package is now cleared when an untracked app comes forward, so
  Rule 6 ("ignore background apps") holds while you are in another app.
- The full-screen blocker is removed when the accessibility service is torn
  down, so disabling the service while blocked can no longer leave an overlay
  covering the screen.
- The dashboard reports the actual failure instead of describing every error as
  "Accessibility Service is off".
- The consent screen no longer offers a "Not now" button that did nothing.

### Changed

- Detection rules moved into `detect/ReelDetector.kt` as pure functions and are
  covered by JVM unit tests (`./gradlew testDebugUnitTest`).
- The settings mirror is a plain app-private `SharedPreferences` cache instead of
  `EncryptedSharedPreferences`; the alpha `androidx.security:security-crypto`
  dependency is gone and the privacy documentation now matches the code.
- Tracked apps, their labels and their view ids live in one native table
  (`util/TrackedApps.kt`); overlay colours live in `colors.xml`.
- Room exports its schema to `android/app/schemas`.
- CI runs the unit tests and builds the release variant (R8/ProGuard), not just
  the debug APK.

### Removed

- Unused code: the app-internal broadcast channel that had no receiver, four
  bridge methods no screen called (`getLimit`, `getSettingsFromDatabase`,
  `openOverlaySettings`, `dismissBlockForFiveMinutes`), four DAO methods, three
  time helpers, the unused `reelcount_blocker` notification channel, an unused
  string, and the hardcoded overlay hex colours.

## [0.1.0] - 2026-11-18

First public source release (React Native).

### Added

- Accessibility Service that counts Instagram Reels, YouTube Shorts, Facebook
  Reels and Snapchat Spotlight using view-id heuristics with six
  anti-false-positive rules (zero-size rejection, visibility requirement,
  1000 ms debounce per view id, 2000 ms dwell time, Stories excluded, foreground
  app only).
- Room persistence: `daily_counts` (one row per day with a per-app JSON
  breakdown) and a single-row `settings` table, plus a SharedPreferences mirror
  for synchronous reads on the accessibility path.
- Foreground service with a persistent "Today: X reels" notification and a Stop
  action, restarted after reboot by `BootReceiver`.
- Draggable floating counter pill with a tap-to-expand per-app breakdown that
  auto-hides after five seconds.
- Daily limit enforcement: automatic `GLOBAL_ACTION_BACK` plus a full-screen
  reminder with a five-minute dismissal, and an all-day lock.
- Native TurboModule bridge (`ReelCount`) exposing counts, settings and
  permission helpers, with `onReelCounted`, `onLimitReached` and
  `onBlockStateChanged` events.
- React Native UI: first-run consent, onboarding with live permission checks,
  dashboard with animated counter and brain-state colour, 7-day and 30-day stats
  with SVG charts, and a settings screen.
- GitHub Actions CI: ESLint, TypeScript, ktlint, debug APK build and artifact
  upload.

### Security

- No `INTERNET`, `ACCESS_NETWORK_STATE` or `AD_ID` permissions in the release
  manifest; `allowBackup` disabled.
