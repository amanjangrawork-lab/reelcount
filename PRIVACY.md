# Privacy

ReelCount collects nothing and sends nothing. There is no server to send it to.

## What ReelCount can see

The Accessibility Service reads two things from the supported apps:

- the package name of the app in the foreground, and
- whether a known video-container view id is present and visible on screen.

It does **not** read text, passwords, messages, photos, search history, account
names or post content. The code never calls `getText()`, never inspects the
clipboard, and never takes screenshots.

The Accessibility Service is configured with `canRetrieveWindowContent` and
`flagIncludeNotImportantViews` because Android needs both to expose the view
ids of player containers. That capability is broader than the one thing the
code asks for (view ids and node bounds), and the app does not use it for
anything else.

## What ReelCount stores

Everything below stays on this device, inside the app's private storage:

- `reelcount.db` (Room/SQLite):
  - `daily_counts`: one row per day with the total and a per-app count.
  - `settings`: your limit, toggles and any all-day lock.
- `SharedPreferences` mirrors for synchronous reads on the accessibility path:
  - settings cache: limits and toggles, not personal content;
  - `reelcount_overlay`: the floating pill's x/y position and visibility;
  - first-run consent flags (accepted flag, acceptance timestamp and consent
    text version) and the onboarding flag.

These preferences are plain, not encrypted — the app makes no claim that they
are. Nothing is backed up: `android:allowBackup` is `false`.

## What leaves the device

Nothing. The release build declares no `INTERNET` permission, so it is not
capable of making a network request even if it tried. There is no analytics SDK,
no crash reporter, no advertising identifier and no `AD_ID` permission.

The only network permission in this repository is in the **debug** manifest,
where Flutter's development connection needs it to communicate with the running
app (hot reload, breakpoints). Debug builds are never published. CI verifies the
release APK with `apkanalyzer`.

## Deleting your data

Uninstalling ReelCount removes the database, the preferences and every count.

## Third parties

None. ReelCount has no accounts, no sign-in and no third-party SDKs.

Questions or concerns: open an issue on the repository.
