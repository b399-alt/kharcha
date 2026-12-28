# Kharcha

Kharcha is an Android-first Flutter expense tracker backed by a Node.js/Express
API and MongoDB. The app includes manual and location-triggered expense entry,
budgets, profile settings, and transaction history. This repository is an
in-progress application, not a claim of production readiness; known
limitations are listed below.

## Architecture

- `lib/`: Flutter UI and services. Authentication and transaction data use the
  configured remote API. Session tokens are stored with `flutter_secure_storage`.
- `server/`: Express API, Mongoose models, auth/session middleware, and
  owner-scoped transaction routes.
- MongoDB stores users, refresh-token session records, and transactions.
- Redis is an optional shared cache and rate-limit store. Configure it before
  running more than one API instance; without it, the API uses the local
  in-memory rate limiter and reads through to MongoDB.
- Profile avatars are resized and sent as WebP on native platforms (JPEG on
  browsers), with server-side size and file-signature validation. Flutter
  decodes avatars at their rendered pixel size; the map tile layer loads only
  tiles in the visible map viewport.
- `ApiConfig` defaults to the current hosted API. Use the
  `KHARCHA_API_URL` Dart define to point a build at another HTTPS deployment.

## Requirements

- Flutter SDK compatible with `pubspec.yaml`
- Android SDK/toolchain supported by the installed Flutter version
- Node.js `>=20.19.0` and npm
- MongoDB deployment (MongoDB Atlas is suitable)

## Run the backend

From `server/`:

1. Install dependencies with `npm ci`.
2. Copy `.env.example` to `.env`.
3. Set `MONGODB_URI` to the database connection string and replace
   `JWT_SECRET` with a randomly generated secret of at least 32 characters.
   The example secret is deliberately rejected by the server.
   `NODE_ENV` must be explicitly set to `development`, `test`, or `production`;
   production startup also requires an explicit `TRUST_PROXY_HOPS` value.
4. Set `REDIS_URL` to enable short-lived, owner-scoped transaction-list caching
   and distributed rate limiting. It is required when deploying multiple API
   replicas; a single instance uses process-local rate limits without Redis.
   For tracing and latency metrics, point `OTEL_EXPORTER_OTLP_ENDPOINT` at an
   OpenTelemetry collector and configure dashboards/alerts at that provider.
5. Configure `CORS_ORIGINS` with exact browser origins if a web client needs
   access. Native mobile requests do not use browser CORS.
6. Run `npm run dev` for local development or `npm start` to start the API.

The API listens on port 4000 unless `PORT` is set. `/health` reports database
and configured Redis readiness. In production, set `NODE_ENV=production`; the
server rejects non-HTTPS requests and refuses to start without an explicit
`TRUST_PROXY_HOPS` value matching the actual trusted reverse-proxy chain
(0-10). Do not trust arbitrary client-supplied forwarding headers.
`API_HEADERS_TIMEOUT_MS`, `API_REQUEST_TIMEOUT_MS`, and
`API_SOCKET_TIMEOUT_MS` bound inbound requests and sockets. Keep `.env` and all
deployment secrets out of version control.

Production deployment assets are included:

- `Dockerfile` and `docker-compose.yml` for a reproducible API, MongoDB, and
  Redis stack.
- `render.yaml` for the existing Render-style Docker deployment.
- `server/scripts/backup-mongodb.sh`,
  `server/scripts/restore-mongodb.sh`, and
  `server/scripts/verify-production.sh`.
- `docs/deployment.md`, `docs/real-device-checklist.md`,
  `docs/data-inventory.md`, `docs/release-verification.md`, and
  `store/google-play-checklist.md`.

## Run and build Flutter

From the repository root:

```sh
flutter pub get
flutter test
flutter run --dart-define=KHARCHA_API_URL=https://your-api.example
```

Build a release APK against the intended HTTPS API:

```sh
flutter build apk --release --build-name=1.0.0 --build-number=1 --dart-define=KHARCHA_API_URL=https://your-api.example
```

Build the Google Play App Bundle with the same release configuration:

```sh
flutter build appbundle --release --build-name=1.0.0 --build-number=1 --dart-define=KHARCHA_API_URL=https://your-api.example
```

Release Gradle tasks require these environment variables, supplied by a
protected local secret store or CI secret manager:

- `KHARCHA_RELEASE_STORE_FILE`: absolute path to the release keystore, kept
  outside the repository.
- `KHARCHA_RELEASE_STORE_PASSWORD`
- `KHARCHA_RELEASE_KEY_ALIAS`
- `KHARCHA_RELEASE_KEY_PASSWORD`

The build fails rather than falling back to the Android debug key when any
release signing value is missing or the keystore path does not exist. Never
commit the keystore or put its passwords in command-line arguments, source
files, or build logs. Create and back up the upload key using your
organization's approved key-management process; key loss can prevent updates
unless Play App Signing recovery is configured. Build numbers must increase
for each uploaded version.

`KHARCHA_API_URL` is compile-time configuration; release builds reject HTTP
URLs. The default URL is the previously configured hosted deployment, but a
successful build does not verify that deployment or update it.

### Production release gate

Before public distribution, deploy and verify the backend with production
secrets, MongoDB TLS/network restrictions and least-privilege credentials,
the correct trusted proxy configuration, and shared Redis if using multiple
replicas. Confirm `/health` returns HTTP 200 from the deployed service, test
backup restoration and rollback procedures, and configure OTLP monitoring
with actionable latency/error alerts. This repository does not provision
those services or contain production credentials.

Complete physical-device testing across supported Android versions for
background location, notification-denial recovery, battery restrictions,
expense persistence, authentication expiry, network interruption, and app
restart. An emulator and automated tests cannot establish real-device
background-delivery behavior.

Publish a privacy policy and, if required, terms of service using the actual
operator identity, contact address, retention/deletion practices, and
third-party processor details. The app sends confirmed-stop coordinates to
OpenStreetMap Nominatim for reverse geocoding. Complete Play Console Data
Safety, background-location declaration/review, account-deletion web URL,
content rating, store listing, and graphics from verified product/legal
information. No policy text, store listing, or review approval is included
here; those cannot be truthfully completed from repository access alone.

## API outline

All JSON endpoints are rooted at `/api`.

| Method | Path | Purpose |
|---|---|---|
| POST | `/auth/signup` | Create an account; response does not reveal whether the email was already registered |
| POST | `/auth/login` | Sign in and issue a 15-minute access token plus rotating refresh token |
| POST | `/auth/refresh` | Rotate a refresh token |
| POST | `/auth/logout` | Revoke the supplied refresh-token session |
| POST | `/auth/logout-all` | Revoke all sessions for the authenticated account |
| DELETE | `/auth/account` | Verify the current password, then delete the user's account, transactions, and sessions |
| GET | `/auth/me` | Read the authenticated profile |
| GET | `/auth/verify-email?token=<token>` | Verify a newly registered email |
| POST | `/auth/resend-verification` | Send a new verification link without revealing account existence |
| POST | `/auth/forgot-password` | Send a password-reset link without revealing account existence |
| GET/POST | `/auth/reset-password` | Open or submit the server-hosted password-reset flow |
| PUT | `/auth/profile`, `/auth/photo` | Update profile fields |
| PUT | `/auth/password` | Change password and invalidate prior sessions |
| PUT | `/auth/budget`, `/auth/alert-threshold` | Update the account's monthly budget and alert preferences |
| GET | `/transactions?limit=100&after=<cursor>&q=<text>` | Search and cursor-page the authenticated user's transactions, newest first |
| GET | `/geocoding/reverse?lat=<latitude>&lng=<longitude>` | Resolve a confirmed stop through the server-configured geocoding provider |
| GET | `/geocoding/autocomplete?query=<place>` | Suggest Nepal place names through Photon using OpenStreetMap data |
| POST | `/transactions` | Create a transaction |
| PUT | `/transactions/:id` | Update an owned transaction |
| DELETE | `/transactions/:id` | Delete an owned transaction |
| DELETE | `/transactions` | Delete all transactions belonging to the authenticated user |

Authenticated routes require `Authorization: Bearer <access-token>`. List
pagination accepts a limit from 1 to 100; the legacy `skip` parameter remains
available for older clients. Search text is literal-escaped and query
parameters are allowlisted. Transaction bodies are allowlisted and validated;
clients cannot set ownership. Create requests may include an
`Idempotency-Key`; reusing it with the same payload returns the original
transaction, while a different payload receives HTTP 409.

## Authentication and security behavior

- New passwords use Argon2id. Existing bcrypt hashes are verified and upgraded
  to Argon2id after a successful login. Passwords require at least 12
  characters and are capped at 256 UTF-8 bytes.
- Access tokens expire after 15 minutes. Opaque refresh tokens expire after 30
  days, rotate on use, and are stored as hashes. Reuse of a rotated token
  revokes its session, except within 30 seconds of the rotation, when it is
  only refused because two requests may have raced.
- Authenticated requests verify both the JWT and its live server-side session.
  Password changes, account deletion, and logout-all revoke server sessions.
- Auth and API endpoints are rate-limited; limits use Redis when configured
  and otherwise are process-local. Signed-in requests are counted per account
  because mobile networks share addresses; failed sign-ins are limited both per
  address and per account. Helmet headers, strict configured CORS,
  request-size limits, HTTPS enforcement, centralized error responses, a
  `user`/`admin` role gate, and owner-scoped transaction queries are enabled.
- Transaction list responses over 1 KiB are Brotli-compressed when accepted.
  Redis caches per-user list pages for five seconds and mutations invalidate
  that user's cache generation.
- Structured request logs omit query strings, request bodies, credentials,
  photos, and remote IP addresses. Request IDs are returned in
  `X-Request-Id`.
- When an OTLP endpoint is configured, HTTP route spans, MongoDB operation
  spans, request counts, and duration histograms are exported. The monitoring
  backend must aggregate the histogram into a p95 dashboard/alert.
- Logout is best-effort if the device cannot reach the server; in that case a
  server-side session may remain usable until it expires or is otherwise
  revoked. Never log access tokens, refresh tokens, passwords, database URIs,
  or profile data.
- Production still requires deployment-specific HTTPS termination, MongoDB
  network restrictions/TLS, secret management, backups, monitoring, and
  operational review. These code changes do not by themselves establish that
  a deployment is secure.

## Using the app without an account

Nobody has to sign up. Without an account, expenses and settings are kept only
on the phone, under the reserved id `guest`, and nothing is sent to the API, so
place lookup is unavailable. On login the app asks before moving those expenses
into the account's upload queue; see `lib/core/services/guest_data.dart`.

## Offline storage and sync

Every added, edited, or deleted expense is written to the app's private
storage before it is sent. If the API can't be reached, the change is shown as
waiting and is uploaded when a connection returns, the app is opened, or a
retry timer fires. Each new expense carries an idempotency key and is repeated
unchanged until the server answers, so a lost reply cannot create a duplicate.
Changes the server refuses are kept, marked **NOT UPLOADED**, for the user to
fix or delete. Files are separated by account; see
`lib/core/services/transaction_store.dart` and `docs/data-inventory.md`.

## Location reminders and privacy

Location reminders use Android location permissions, a foreground location
service (including the `WAKE_LOCK` permission required by its configured wake
lock), stop detection, reverse geocoding through an authenticated Kharcha API
proxy, and local notifications. The proxy forwards confirmed-stop coordinates
to the configured HTTPS Nominatim-compatible provider, applies a shared
1.1-second request interval, and caches successful lookups. Manual place
autocomplete uses Photon, an open-source search service built on OpenStreetMap
data; its results are cached as well. The public Photon instance is a shared
service with no availability guarantee, so deployments with substantial
autocomplete traffic should use a self-hosted Photon instance. Configure Redis when multiple API
replicas are used so reverse-geocoding provider limits are shared.
The public Nominatim service is subject to its
[usage policy](https://operations.osmfoundation.org/policies/nominatim/);
configure a provider endpoint that satisfies the app-wide request limit and
can be switched without updating the mobile client.
When an expense is saved, its place and coordinates are stored with the user's
transaction.
Location access must be enabled and permitted; Android background execution,
notification permissions, battery settings, and device policy can delay or
prevent reminders. Tracking is not guaranteed after force-stop or when the OS
restricts the app. Location-based prompts are not remote push notifications.
Do not enable background tracking without the user's consent.

## Tests

Backend helper and MongoDB-backed API integration tests (the latter starts an
ephemeral MongoDB instance):

```sh
cd server
npm test
npm audit --omit=dev
```

Flutter checks:

```sh
flutter analyze
flutter test
```

The backend suite covers password migration, photo validation, query/cursor
handling, transaction ownership, idempotency, paging, and Brotli responses.
Flutter checks include the search debounce and notification quick-log path;
automated device integration coverage for real GPS/background execution is
still required.

## Current limitations

The implementation does not yet satisfy the full production-readiness scope:

- Email verification and password reset are implemented server-side. Production
  delivery requires `BREVO_API_KEY` and `EMAIL_FROM`, or `EMAIL_WEBHOOK_URL`, `EMAIL_WEBHOOK_TOKEN` (when required by
  the provider), `KHARCHA_PUBLIC_API_URL`, and either provider-compatible
  verification/reset URLs or the default API routes. The provider credentials
  are server-only and must not be compiled into the app.
  Account deletion is available in the app and requires the current password;
  a public account-deletion URL for the Play listing still must be hosted.
- Expenses work offline, but signing up, signing in, budgets, and profile
  changes need the API. Uploads run while the app or its location service is
  running; Android does not wake a closed app to upload. If two devices edit
  the same expense, the last upload wins.
- The app downloads the full expense list on refresh; incremental loading is
  still needed for very large accounts.
- Redis is optional. Until `REDIS_URL` is configured, cache reads are bypassed
  and rate limits are per-process, so multiple API replicas need a shared
  Redis deployment first.
- Authentication is bearer-token based for Flutter and does not use browser
  cookies. Secure cookies are not applicable unless a cookie-authenticated web
  client is introduced, in which case CSRF protections are also required.
- This repository does not define a production load balancer, MongoDB backup
  destination/retention policy, deployment rollback provider, or operations
  dashboard. Those require deployment-specific credentials and recovery
  targets; do not treat the in-process health route as a substitute.
- There are no current server-side heavy jobs or outbound service calls, so a
  queue or circuit breaker would be unused scaffolding rather than a working
  feature. Add those when report generation or another heavy remote operation
  moves to the backend.
- `SQL` injection does not apply to this MongoDB API; untrusted query objects
  are not passed through, and search input is escaped before it reaches Mongo.
- Dashboard, history, reports, map, and expense-entry transaction data use the
  authenticated transaction store; category names and icons are bundled
  reference data, not user-customizable categories.
- "Auto-detect currency abroad" switches to USD everywhere outside Nepal, and
  all conversion rates are fixed approximations built into the app.
- Tracking does not restart by itself after the phone reboots; it resumes the
  next time the app is opened.
- Family classification can be represented, but shared family accounts,
  invitations, and membership permissions are not implemented.
- Bill splits are not persisted; category-specific budgets, budget history,
  durable/threshold-deduplicated alerts, CSV/JSON export, and multi-currency
  conversion are not implemented.
- There is no general audit-log infrastructure. Integration coverage exists
  for core authentication and transaction behavior, but is not a substitute
  for production end-to-end, device, and recovery testing.

Deploy the backend and mobile app as a coordinated change when changing API
contracts. Configure the backend URL and secrets independently for development
and production; never put backend secrets in the Flutter app.
