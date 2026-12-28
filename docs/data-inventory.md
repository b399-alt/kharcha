# Kharcha data inventory

## Account and authentication

- Name
- Email address
- Password hash
- Profile photo
- Email and password reset state
- Refresh/session identifiers
- Monthly budget and alert preferences

## Expense and location

- Amount and display currency
- Date and time
- Place name and optional geographic coordinates
- Visit duration and arrival/departure metadata
- Category, payment method, expense type, client name, and notes

## Stored on the phone

- Session tokens and basic profile (without photo), in encrypted storage
- The last downloaded expense list and changes waiting to upload, in the
  app's private storage, separated by account
- App settings

Without an account, expenses, places, budget, and settings exist only here and
are never sent. Logging in offers to add them; nothing is added without consent.

Android cloud backup and device transfer are disabled for all of it. Signing
out removes the tokens, profile, and downloaded list. Unsent changes remain
until that account signs in again, or its data or account is deleted.

## Processing and infrastructure

- Reverse-geocoded place names
- API request IDs and structured logs
- Redis cached transaction-list generations
- OpenTelemetry traces/metrics if configured

The app does not need to send plain credentials or profile photos in logs.
Location is optional and coordinates are sent to the authenticated server
geocoding proxy before Nominatim lookup. The privacy policy must be published
with the actual operator name, contact, retention period, and processors before
store submission.
