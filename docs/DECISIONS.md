# ReelCount v2 — Decisions

One line per decision. Add the date and the reason.

- 2026-12-23 — v1 had no git repo. `git init` + baseline commit `0243cac`
  before any v2 work. Reason: no version history for a working, phone-tested app.
- 2026-12-23 — v2 lives in a new folder `reelcount-flutter-v2`. v1 stays as
  reference and known-good build. Reason: user choice.
- 2026-12-23 — Kotlin core copied unchanged into v2. Reason: device-verified,
  21 unit tests cover it, rewrite adds risk only.
- 2026-12-23 — App id stays `com.reelcount`. Reason: v2 installs over v1 and
  keeps counts and settings.
- 2026-12-23 — Native calls behind a `ReelCountGateway` interface. Reason:
  screens can be widget-tested with a fake instead of the platform channel.
- 2026-12-23 — Strict analyzer on (casts, inference, raw types) plus the lint
  rules from the code review skill. Reason: catch weak typing early.
- 2026-12-23 — Parity first, features later. Reason: rebuild should not change
  behavior; new features need their own design.
- 2026-12-23 — Screens catch `ParallelWaitError` in addition to `Exception`.
  Reason: a record `Future.wait` wraps any one failure in that `Error` type,
  so `on Exception` missed it (found by the Today failure test).
- 2026-12-23 — Settings footer shows `appVersion` from `theme/app_theme.dart`
  (`0.2.0`), kept in step with `pubspec.yaml`. Reason: no package-info
  dependency needed for one string.
- 2026-12-23 — Chart widgets (`BarChart`, `LineChart`, `DonutChart`) copied
  into `lib/widgets/charts.dart` from v1, ported with package imports. Reason:
  parity, and they are already separate widgets, not `_build*` methods.
- 2026-12-31 — Release builds sign with a private keystore configured in
  `android/keystore.properties` (git-ignored) or the `storeFile`,
  `storePassword`, `keyAlias` and `keyPassword` environment variables. The
  committed development key was removed. Reason: a public key in the repo lets
  anyone sign a fake update. The old v1 signature match is dropped. Without a
  configured key, release falls back to debug signing.
- 2026-12-26 — Removed `fallbackToDestructiveMigration()`. Reason: a schema
  change must not wipe counts and settings; Room now throws when a migration is
  missing. Schema is exported to `android/app/schemas`; add a `Migration` to
  `MIGRATIONS` with each version bump.
- 2026-12-28 — v2 is the surviving project; ported v1's CI, BUILD_CHECKLIST,
  CHANGELOG, CONTRIBUTING and PRIVACY docs so the React Native app can be
  deleted. Reason: single project to maintain, no lost release or contribution
  knowledge.
- 2026-12-28 — Added the four tracked packages to `<queries>` in the Android
  manifest. Reason: Android 11+ package visibility hid their launcher labels and
  icons from `ReelCountBridge.getTrackedApps()`, leaving Settings with an empty
  app list on device. Narrow `<queries>` avoids `QUERY_ALL_PACKAGES`.
- 2026-12-28 — Checked `rootInActiveWindow` before clearing foreground ownership
  on `TYPE_WINDOW_STATE_CHANGED`. Reason: SystemUI notifications, toasts, IME and
  the blocker overlay emit the same event while a tracked app is still on screen;
  clearing ownership hid the counter pill mid-scroll.
- 2026-12-28 — Formatted all Kotlin sources with ktlint 1.2.1 and bumped the
  version to `0.2.1+5`. Reason: match the formatting gate v1 CI enforced and
  mark the device-fix/parity release.
