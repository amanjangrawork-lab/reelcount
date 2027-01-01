# ReelCount v2 — Plan

Each milestone ends in something runnable. Check a box only after its checks
pass.

## M0 — Backup and scaffold

- [x] `git init` in `reelcount-flutter/`, baseline commit `0243cac`.
- [x] `flutter create` -> `reelcount-flutter-v2/` (Android only).
- [x] v2 has its own git repo and first commit.

## M1 — Foundation (no UI)

- [x] Models: `TrackedApp`, `TrackedAppInfo`, `DailyTotal`, `RangeSummary`,
      `ReelCountSettings`, sealed `ReelCountEvent`.
- [x] `utils/streak.dart`: `goodDayStreak`, `hasCounts`.
- [x] Theme: colours, spacing, `brainState`, `clampLimit`, `buildTheme`,
      shared widgets (`AppCard`, `SectionTitle`, `WarningBanner`,
      `PrimaryButton`).
- [x] `ReelCountGateway` interface + `NativeReelCountGateway`.
- [x] `storage/first_run.dart` for consent and onboarding flags.
- [x] Tests for models, theme, streak, gateway.
- [x] `flutter analyze` clean, `flutter test` green.

## M2 — Native core

- [x] Copy Kotlin sources, resources, manifest entries, Gradle config from v1.
- [x] App id `com.reelcount`, label ReelCount.
- [x] Kotlin unit tests pass (`:app:testDebugUnitTest`).
- [x] `flutter build apk --debug` succeeds.

## M3 — App shell

- [x] Gate: loading -> consent -> onboarding -> tabs.
- [x] Tab shell: Today, Stats, Settings (placeholders until M4-M6).
- [x] Widget tests for the gate and shell with a fake gateway.

## M4 — Today screen

- [x] Counter card: count, limit pill, brain state, streak line.
- [x] Limit bottom sheet -> `setLimit`.
- [x] Live updates from `events` stream.
- [x] Widget tests.

## M5 — Stats screen

- [x] 7-day bar chart, range cards, per-app donut.
- [x] Chart widget tests.

## M6 — Settings screen

- [x] Permission card (accessibility, overlay, notifications).
- [x] Block toggle, overlay toggle, per-app toggles with icons.
- [x] All-day lock presets, live countdown, "End lock now".
- [x] Widget tests.

## M7 — Phone verification

Verified on a physical Android device (`adb devices`: `ZA2234CBCQ`) with the
`0.2.1+5` release APK. Two real bugs were found and fixed during this pass:
missing `<queries>` entries hid installed apps from Settings, and system
window-state events cleared foreground ownership mid-scroll.

- [x] App launch, consent/onboarding gate, Today, Stats and Settings tabs.
- [x] Installed tracked apps listed with launcher names (Instagram, YouTube).
- [x] Counting: YouTube Shorts swipes increment the counter and the persistent
      notification; Today shows the live total and per-app breakdown.
- [x] Floating counter pill window appears while in Shorts.
- [x] Limit sheet saves a new limit (10, 100) and updates the counter line.
- [x] Limit + blocker enabled: full-screen overlay appears once the limit is hit.
- [x] Streak line and brain state render.
- [ ] All-day lock countdown and "End lock now" on device (covered by widget
      tests only).
- [ ] Home screen widget on device (code and ProGuard rules present, not
      visually verified).
- [ ] Instagram Reels, Facebook Reels and Snapchat Spotlight view ids on device
      (only those apps installed on the verification phone are checked).

## M8 — Release readiness

- [x] Release signing uses a private keystore from `android/keystore.properties`
      or environment variables; the committed dev key is removed. Release falls
      back to debug signing when no key is set.
- [x] Room migration setting: `fallbackToDestructiveMigration()` removed;
      missing migrations now fail instead of wiping data.
- [x] README, BUILD_CHECKLIST, CHANGELOG, CONTRIBUTING, PRIVACY and docs
      updated so v2 stands alone.
- [x] GitHub Actions CI: Flutter analyze/test/builds, ktlint, Kotlin unit tests,
      `apkanalyzer` permission allowlist check, APK and Room schema artifacts.
- [x] `flutter build apk --release` succeeds. `INTERNET` is declared only for
      the in-app updater added in 0.2.4.

## Later (needs a design first)

- 80% nudge notification, weekly goal card, best/worst day, CSV export,
  pause counting for 1 hour.
