# Privacy

ReelCount collects nothing and sends nothing. There is no ReelCount server. The
only network request is the in-app update check to GitHub, described below.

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

Your counts never leave the phone. The app's only network use is the in-app
update check:

- When the Today tab opens (and when you pull to refresh), the app asks GitHub's
  public release API for the latest ReelCount release:
  `https://api.github.com/repos/amanjangrawork-lab/reelcount/releases/latest`.
  GitHub receives the phone's IP address and the request headers, as it does for
  any web request.
- If a newer release exists, the Today tab shows an Update button. Only when you
  tap it, the app downloads the APK from the repository's release page and opens
  Android's installer.

No other network request is made. No counts, settings or personal data are sent.
There is no analytics SDK, no crash reporter, no advertising identifier and no
`AD_ID` permission.

The release declares `INTERNET` for this update path only and
`REQUEST_INSTALL_PACKAGES` for Android's installer. It declares no
`ACCESS_NETWORK_STATE` permission. The debug manifest also has `INTERNET` for
Flutter's development connection; debug builds are never published. CI checks
each release APK's permission list with `apkanalyzer`.

## Deleting your data

Uninstalling ReelCount removes the database, the preferences and every count.

## Third parties

None. ReelCount has no accounts, no sign-in and no third-party SDKs. App releases
are hosted on GitHub, so the update check and download reach GitHub only.

Questions or concerns: open an issue on the repository.
