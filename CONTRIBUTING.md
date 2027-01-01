# Contributing to ReelCount

Thanks for helping. ReelCount is deliberately small and private; changes that
add analytics, ads or any network use beyond the GitHub update check will not
be accepted.

## Adding support for a new app

Detection is driven by one native table. Three places need to agree:

1. **`android/app/src/main/kotlin/com/reelcount/util/TrackedApps.kt`** — add the
   package name constant, include it in `ALL`, add a label in `displayName`, and
   add its view ids to `VIEW_IDS`:

   ```kotlin
   NEW_APP to listOf("reel_player_page_container"),
   ```

   Use the shortest stable suffix of the view id, without the `package:id/`
   prefix. Any id that starts with `reel_player_` is accepted automatically, so a
   new app that follows that convention needs only the package name. The per-app
   toggles, the JSON blobs and the charts pick the new app up automatically.

2. **`android/app/src/main/AndroidManifest.xml`** — add the package to
   `<queries>`. On Android 11+ the bridge cannot read a launcher label or icon
   for packages outside `<queries>`, and the settings screen will not list the
   app. Do not use `QUERY_ALL_PACKAGES`.

3. **`test/support/fake_gateway.dart`** (and any tests that assume a fixed list
   of tracked apps) — add the app to the fake's default app list so widget tests
   stay representative. Donut chart colours cycle automatically.

The accessibility service reads `TrackedApps.VIEW_IDS`; it does not keep its own
copy, and a new view id must not be added anywhere else.

### Finding the view ids on a device

```bash
adb shell settings put secure enabled_accessibility_services com.reelcount/.service.ReelCountAccessibilityService
adb shell uiautomator dump /sdcard/window_dump.xml
adb pull /sdcard/window_dump.xml
```

Open the Reels/Shorts surface, dump again and diff the dumps. The container that
appears when a reel is on screen is the candidate. Add the shortest suffix that
is still unique (for example `clips_viewer_view_pager`).

Never add ids that begin with `reel_viewer_`: those are Stories and counting them
would inflate every number.

## Rules for detection changes

The six anti-false-positive rules in `detect/ReelDetector.kt` exist because these
apps emit many events that look like a reel but are not. Any change must keep all
of them, and each one has a unit test in
`android/app/src/test/java/com/reelcount/detect/ReelDetectorTest.kt`:

1. Reject zero-sized nodes.
2. Require `isVisibleToUser`.
3. Debounce one increment per view id per 1000 ms.
4. Require 2000 ms of visibility before counting.
5. Never count `reel_viewer_*` (Stories).
6. Ignore events from apps that are not in the foreground.

## Local checks

```bash
flutter pub get
flutter analyze
dart format --output=none --set-exit-if-changed lib test
flutter test
flutter build apk --debug
flutter build apk --release --obfuscate --split-debug-info=build/symbols
curl -sSLO https://github.com/pinterest/ktlint/releases/download/1.2.1/ktlint && chmod +x ktlint
./ktlint "android/app/src/main/kotlin/**/*.kt" "android/app/src/test/java/**/*.kt"
cd android && ./gradlew :app:testDebugUnitTest
```

A behaviour change to detection, settings or a screen needs a failing test
first. Kotlin tests are plain JVM JUnit; Dart tests use `FakeGateway`, so neither
suite needs a device or emulator.

## Commit style

Short imperative subjects, one logical change per commit. Include the reason in
the body when the change is not obvious. Please run the checks above before
opening a pull request.

## License

By contributing you agree that your contribution is licensed under GPL-3.0,
matching the rest of the project.
