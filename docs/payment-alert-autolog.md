# Auto-log from eSewa and Khalti alerts

Status: parser only, on branch `auto-log-payment-alerts`. Not wired into the
app yet.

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

1. Notification listener service (Android only), for example
   `flutter_notification_listener`, filtering on the two package names.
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
