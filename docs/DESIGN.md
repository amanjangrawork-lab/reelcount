# ReelCount v2 — Design

Date: 2026-12-23
Status: approved direction (user chose "new folder beside the old one").
Updated 2026-12-28: v2 is now the surviving project with full feature, CI and
docs parity with the React Native app. The notes below describe the original
rebuild direction; sections referring to Kotlin as "copied unchanged" or to
`reelcount-flutter/` as an active project are historical.

## Goal

Rebuild the Flutter layer of ReelCount from zero in `reelcount-flutter-v2`,
using the project skills, and reach the same behavior as the current app.
The old project stays untouched in `reelcount-flutter/` (now a git repo with a
baseline commit).

## Why

- The current Dart code grew feature by feature. Widgets call static native
  methods directly, which makes screens hard to test without the platform
  channel.
- The analyzer is on default lints only.
- We now have skills for Flutter code review, Dart patterns, systematic
  debugging, TDD, verification and brainstorming. The rebuild applies them
  from the first line.

## What the app does (same as v1)

- Counts Reels and Shorts on the phone with an accessibility service.
- Daily limit (10..500, step 10), per-app toggles, blocker overlay.
- All-day lock with countdown, home screen widget, stats charts.
- Consent screen and onboarding. No network use at first (INTERNET was added in 0.2.4 for in-app updates only).

## Non-goals

- No new user-facing features during the rebuild. Parity first.
- No change to counting or blocking behavior.
- No change to release signing or the Room destructive migration setting.

## Constraints

- GPL-3.0, on-device data only; the only network use is the GitHub update check from 0.2.4 on.
- Small dependency set: `flutter`, `material_ui`, `shared_preferences`,
  `flutter_test`, `flutter_lints`.
- Kotlin core is device-verified. It is copied unchanged into v2.
- App id stays `com.reelcount`, so installing v2 updates the old app and keeps
  its data.

## Approaches considered

1. **Full rewrite of Dart and Kotlin from zero.** Rejected: the Kotlin
   counting service and overlays took several phone test rounds. A rewrite
   risks regressions with no user gain.
2. **Rebuild Dart layer from zero, copy Kotlin core unchanged.** Picked:
   main gain is in the Dart layer; Kotlin already has 21 unit tests.
3. **Refactor v1 in place.** Rejected: user asked for a new folder, and v1
   stays as the known-good reference on the phone.

## Architecture (v2)

```
lib/
  main.dart                    entry
  app.dart                     gate: loading -> consent -> onboarding -> tabs
  models/models.dart           immutable data + platform map parsing
  services/reelcount_gateway.dart  interface + native MethodChannel impl
  storage/first_run.dart       consent + onboarding flags
  theme/app_theme.dart         colours, spacing, limit rules, shared widgets
  utils/streak.dart            good-day streak
  screens/                     today, stats, settings, onboarding, shell
  widgets/                     charts, app icon
test/                          unit + widget tests with fake gateway
android/                       Kotlin core copied from v1
```

Rules taken from the skills:

- `flutter-dart-code-review`: strict analyzer, package imports, `const`
  wherever possible, no logic in `build()`, timers cancelled in `dispose()`,
  `mounted` check after `await`, tap targets >= 48 px, error text not only
  colour.
- `dart-flutter-patterns`: immutable models, sealed event types, widget
  classes not `_build*` methods, gateway injected into screens so tests use
  a fake.
- `systematic-debugging` + `verification-before-completion`: each milestone
  ends with real command output (analyze, test, build).
- `test-driven-development`: each unit and widget gets a failing test first.
- `brainstorming`: feature ideas come after parity, one design at a time.

## Milestones

See `docs/PLAN.md`.

## Left to the builder

- Exact widget split inside each screen.
- Whether `material_ui` stays or moves to plain `package:flutter/material.dart`
  (kept for now to match v1 rendering).
