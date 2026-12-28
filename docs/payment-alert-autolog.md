# Auto-log from eSewa and Khalti alerts

Status: parser plus a debug-only test screen, on branch
`auto-log-payment-alerts`. Nothing is saved as an expense yet.

## Done

- `lib/features/auto_log/data/payment_alert_parser.dart` reads a notification
  from eSewa (`com.f1soft.esewa`) or Khalti (`com.khalti`) and returns the
  amount, the merchant when named, and a stable key. Every other app is
  ignored.
- Skips security codes, money coming in (received, cashback, refund, wallet
  load), alerts with no amount, and alerts with two different amounts.
- The key fits the server's Idempotency-Key rule, so a re-posted notification
  cannot create a second expense. `matchesExistingExpense` spots a payment the
  user already logged by hand (same amount within 10 minutes).
- `paymentMethod` will be `esewa` or `khalti`, which the server already
  accepts.

## Test screen (debug builds only)

Profile > AUTO-LOG TEST > Test eSewa and Khalti alerts. It explains what is
read, asks for agreement, then opens Android's notification access page.
Once on, it lists each eSewa or Khalti alert with what the parser made of it,
can check alerts already in the tray, and has a Copy button so the real alert
texts can be pasted back for tuning. It uses `notification_listener_service`,
which only listens while the app is running.

The `Auto-log test APK` workflow builds a debug arm64 APK and runs
`flutter analyze` and `flutter test` on every push to this branch.

## The wording is guessed

No real alert text has been checked yet. Before relying on this, collect
screenshots of real notifications from both apps for:

- a payment to a merchant or QR
- money sent to a person
- money received
- a wallet load from a bank
- a cashback or refund
- an OTP

Put them in `test/payment_alert_parser_test.dart` in place of the guessed
samples, and adjust the patterns until they pass. Also confirm both package
names on a real phone.

## Still to build

1. Background listening when the app is closed, for example with
   `flutter_notification_listener`.
2. In-app disclosure with a tap to agree, shown right before opening
   Android's notification access setting (Play User Data policy).
3. Settings toggle in the profile screen, and the offer after the first
   manual expense.
4. Save through `TransactionStore.add` with the current location, the
   dedupe key as the id, and an "Auto-logged from eSewa/Khalti" label with
   undo.
5. Data Safety: the amount and merchant sent to the server are purchase
   history. Update `docs/data-inventory.md` and
   `store/google-play-checklist.md`.
6. Install testers through Play internal testing, since Play Protect can
   block sideloaded apps that ask for notification access.
