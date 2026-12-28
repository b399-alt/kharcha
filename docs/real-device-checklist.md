# Real-device release checklist

Do not mark a scenario passed until the operator observes it on a physical
Android device. Emulators and unit tests do not verify Android background
execution or notification delivery.

Required devices:

- One current Android 14-16 device.
- One low-end Android 12-13 device.
- The oldest Android API supported by the app, currently Android 7/API 24.

Test matrix:

| Scenario | Required result |
| --- | --- |
| Notification permission denied | No crash; settings recovery is clear |
| Notification permission granted | Spend prompt channel receives a visible notification |
| Foreground location grant | Tracking starts and status is accurate |
| Background location grant | Foreground service remains active with screen off |
| Location permission denied | Tracking stops or is not started without crashing |
| Battery optimization restricted | Behavior is disclosed; no exemption claim is made |
| Confirmed stop and exit | Exactly one prompt is created for one visit |
| Notification tap | Spend sheet opens with place, time, coordinates, and visit duration |
| Inline amount reply | Expense posts exactly once with stable idempotency |
| Sheet amount save | Expense persists and dashboard/history refresh |
| Edit/delete expense | Dashboard and history totals update |
| Login expiry and refresh | Session refreshes or logout returns to login cleanly |
| Network interruption | Offline behavior and retry do not duplicate transactions |
| Offline expense, app killed, reconnect | Expense shows WAITING TO UPLOAD, then uploads exactly once |
| Start without an account, add expenses, restart the phone | Expenses and budget are still there; nothing is uploaded |
| Visit without an account | Reminder arrives; the place name can be typed and is suggested next time |
| Log in after using the app without an account | Asks first; adding uploads each expense exactly once |
| Choose Not now, then log out | Expenses are still there without an account and were not uploaded |
| Start the app in airplane mode | Opens to saved expenses without asking to sign in |
| Inline reply while offline | "Amount kept on this phone" appears; it uploads after the app opens online |
| Sync only on Wi-Fi, on mobile data | Expense waits, then uploads when Wi-Fi connects |
| Detected cafe, shop, and supermarket | Category is pre-selected sensibly and can be changed |
| Daily summary and weekly digest | Arrive at the scheduled time, including after a restart |
| Rate the app | Opens Kharcha's Play Store page (after the listing is live) |
| App kill/restart | Existing tracking preference and launch-tap payload behave correctly |
| Account deletion | Account, transactions, and sessions are removed |
| Upgrade install | Existing session and data survive upgrade |

Record device model, Android version, build number, date, and signed artifact
SHA-256 for each run.
