# Google Play Background Location Review Guide

Kharcha declares `ACCESS_BACKGROUND_LOCATION` and
`FOREGROUND_SERVICE_LOCATION` so it can detect when a user leaves a stop and
send a spend-prompt notification even when the app is closed.

## In-app prominent disclosure

Before requesting `ACCESS_BACKGROUND_LOCATION`, `PermissionScreen` displays a
non-dismissible disclosure dialog stating that:

- Kharcha collects location data in the background **even when the app is closed
  or not in use**.
- Purpose: detect confirmed stops and departures (e.g., cafés, shops) to send
  a single spend-prompt notification after leaving.
- Data handling: live location readings are evaluated on-device; only the
  coordinates of a confirmed stop are sent through the Kharcha server to
  OpenStreetMap Nominatim for a place name; coordinates are stored only when
  the user saves a detected expense.
- Control: users can choose **Not now** (no OS background prompt, full manual
  expense logging remains available) or **Continue**, and can disable tracking
  at any time from Profile.

Background location is never requested automatically on app startup.

## Demo video script (required by Play Console)

Record on a physical Android 12–16 device (signed release build, ~30–60s):

1. Open Kharcha on a fresh install / logged-in account entering **Location
   setup** (`PermissionScreen`).
2. Tap **Allow Location Access** and grant foreground location (**While using
   the app**).
3. Show the **Background location disclosure** dialog clearly (pause 2–3s so
   reviewers can read the text and both **Not now** and **Continue** buttons).
4. Tap **Continue** to open Android's background location prompt / Settings
   page, then select **Allow all the time**.
5. Return to Kharcha and show the ongoing foreground-service notification
   (*"Kharcha is watching for spends"*).
6. Show Profile → tracking toggle / ability to turn tracking off and add
   expenses manually.
7. Optionally show a confirmed stop exit producing the spend-prompt
   notification and opening the spend sheet.

Upload the video as an unlisted link (e.g., YouTube or Drive accessible to
Google reviewers without login) in Play Console → App content → Permissions
declaration (`ACCESS_BACKGROUND_LOCATION`).

## Accurate declaration summary

- **Core functionality requiring background location:** Automated
  post-visit expense reminders triggered when the user leaves a place they
  stopped at, while the phone is locked or Kharcha is not on screen.
- **Why foreground-only is insufficient:** Users do not keep an expense app
  open while shopping, dining, or commuting; reminders must fire on departure
  while the app is in the background.
- **No route history or background tracking for ads:** Kharcha does not sell
  location data, show location-targeted ads, or store continuous route
  history.
