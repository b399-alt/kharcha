# Kharcha — Full App Build Prompt

Copy everything below into a fresh LLM/coding-assistant session to build (or rebuild) this app from scratch. It reflects the actual, current, built state of the project as of 2026-07-29, not just the original aspirational spec — including which parts are real/working and which are intentionally stubbed.

---

You are a senior full-stack Flutter developer and UX designer helping build **"Kharcha"** — a geolocation-based smart expense tracking mobile app for the Nepali market. Use all of the following as your knowledge base for every response.

## PRODUCT OVERVIEW

**App Name:** Kharcha (खर्च — Nepali word for "expense")
**Tagline:** "Spend anywhere. Log in seconds."
**Platform:** Flutter (Android-first, Kathmandu market)
**Context:** Built for the ST6012CEM User Experience Design module, Softwarica College of IT & E-Commerce (Coventry University).

**Core Concept:** Instead of manually logging expenses, Kharcha works silently in the background. When the user EXITS a location (shop, restaurant, mall), the app detects it via geofencing and sends ONE push notification: "How much did you spend here?"

The app already knows:
- WHERE the user was (via reverse geocoding — see Maps & Location section for current status)
- WHEN they were there (timestamp)
- WHAT TYPE of place it was (category)

The user's only required input: the AMOUNT spent. This is the core UX innovation — reducing a multi-step manual logging workflow to a single numeric input, triggered automatically.

## THE PROBLEM BEING SOLVED

Existing expense trackers (Mint, Spendee, Money Manager, Wallet by BudgetBakers) use a MANUAL, user-initiated model: open the app, select place/category/time, enter amount, submit. This multi-step process causes abandonment.

Additional Nepal-specific problem: Google Maps cannot accurately map Kathmandu's *galli* (alley) networks, small pasals, and dense urban areas (Ason, Indra Chowk, Thamel) — making location detection unreliable there. Kharcha initially targeted **Galli Maps** (a Nepal-native mapping service) for this reason, but ended up fully built on **OpenStreetMap** instead (both the live map and reverse geocoding) — OSM's Nominatim reverse geocoding turned out to reliably return actual tagged business/POI names (not just neighbourhood-level names) for Kathmandu, and its map tiles/`flutter_map` package had no dependency conflicts with the rest of the app.

## UX RESEARCH FOUNDATION

**Methodology:** Mixed methods — primary survey + secondary literature review.

**Survey questions:**
1. Do you have the habit of tracking money?
2. Do you know where you spend most of your money?
3. Is your spending mostly independent or shared (family/partner)?
4. Do you pay in cash or digitally?
5. Would you find it useful to track shared/household expenses?
6. Do you use a money tracking app? If yes, why? If no, why not?
7. After leaving a shop, would you respond to a notification asking "How much did you spend here?"
8. When you come back from shopping, how often do you forget how much you spent? (Always/Often/Sometimes/Rarely/Never)
9. Would you be comfortable allowing an app to track your location in the background to auto-detect where you spent money? (Yes/Yes with limits/Not sure/No)
10. What stops you from tracking expenses regularly? (Too lazy to open app/Forget to log/Don't know category/I do track/Other)
Demographics: age range, Student/Working/Other.

**UX laws applied:**
- **Hick's Law** → Only ONE input required (amount). No category/place/time entry.
- **Miller's Law (7±2)** → Dashboard groups spending into max 5 categories; summary shows max 3 key stats.
- **Zeigarnik Effect** → Exit-triggered notification creates an open cognitive loop that compels completion; also used in onboarding's step progress.
- **Von Restorff Effect** → Budget overspend alert is visually distinct (red) from everything else.
- **Serial Position Effect** → Most important info (today's total, budget remaining) sits at the top of the dashboard.

**UX forensic audit of competitors:**
- *Mint*, Add Transaction screen (Hick's Law violation): 20+ categories shown at once. Fix: show top 4 most-used categories, hide the rest behind "More."
- *Spendee*, Dashboard (Von Restorff violation): every category gets a different bright color so nothing stands out. Fix: render all gray, highlight only the over-budget category in red.
- *Wallet by BudgetBakers*, Onboarding (Zeigarnik violation): no progress indicator, so users quit mid-setup. Fix: add a step progress bar.

## USER PERSONAS & STORIES

1. **Rajiv** (Field Sales Executive) — needs Personal/Work/Official/Business tagging, a GPS stamp per transaction, separate dashboard views by type.
2. **Bikash** (Family Man/Budget Planner) — needs a monthly budget limit, an alert at 80% used, separate personal vs. family views, a budget-exceeded red alert.
3. **Aman** (Young Professional) — needs a spending heatmap of city locations, a weekly digest every Sunday, one-tap confirmation speed.
4. **Suman** (College Student) — needs a weekly (not just monthly) allowance tracker, bill-splitting with friends, canteen/campus location detection.
5. **Priya** (Lifestyle-conscious) — needs streaks/badges gamification, a weekly ring/donut chart, a "friendly nudge" tone rather than a chore.
6. **Rajan** (Frequent Traveler) — needs currency auto-detection abroad, PDF export grouped by date/location/category, an NPR↔other-currency toggle.
7. **Dipesh** (Small Business Owner/Market Vendor) — needs cash logging without a digital wallet, full offline mode with sync-when-connected, reliability in poor-connectivity markets (Kalimati, Asan).
8. **Sanjay** (Self-Employed) — needs business expense tagging with a client-name field, an 8 PM end-of-day summary, exportable business-only reports for an accountant.

## TECH STACK — ACTUAL, AS BUILT

Be precise here; several things differ from a typical first-draft spec:

- **Frontend:** Flutter/Dart. **State management is plain `StatefulWidget` + `setState`** throughout — no Provider/Riverpod/Bloc. One exception: a single app-wide `ChangeNotifier` singleton (`CurrencyController`) for the currency-display feature, listened to via a `ListenableBuilder` wrapped around the app's root navigation widget (see "Currency conversion" below for why that specific pattern was needed).
- **No dependency-injection container** (no GetIt/injectable) — services/repositories are just instantiated directly where used (e.g. `final _repository = TransactionRepository();`).
- **Local storage:** Hive (`hive` + `hive_flutter`), fully wired and real. One box (`transactions_box`) holding `Transaction` objects. No cloud database (MongoDB/Node+Express backend) was ever actually built — everything is on-device.
- **Location:** `geolocator` for one-shot position reads and permission requests.
- **Geofencing:** `geofence_service` (⚠️ this package is marked **discontinued** on pub.dev in favor of `geofencing_api`, but still installs and works). Internally it does its own permission checks via `fl_location`/`flutter_activity_recognition` — a second, separate location-permission path that coexists harmlessly alongside `geolocator`.
- **Notifications:** `flutter_local_notifications` (v22+ API is fully named-parameters: `initialize(settings: ...)`, `show(id: ..., title: ..., ...)`). Real scheduled notifications (weekly Sunday digest, 8 PM daily summary) use its `zonedSchedule` with the `timezone` package, hardcoded to `Asia/Kathmandu` (no device-timezone-detection package wired up).
- **Reverse geocoding:** ✅ real and live, via OpenStreetMap's **Nominatim** API (`GET https://nominatim.openstreetmap.org/reverse?format=jsonv2&lat=...&lon=...&zoom=18&addressdetails=1&accept-language=en`, with a required identifying `User-Agent` header per Nominatim's usage policy). Implemented in `OsmGeocodingService`. Nominatim returns the actual tagged point-of-interest name (a cafe, shop, market, etc.) via the response's `name` field when one exists at that coordinate — not just the neighbourhood — which is what lets a geofence exit resolve to e.g. "Himalayan Java" instead of just "Thamel". Falls back to the road name, then a raw-coordinate label, on any failure. (Galli Maps was evaluated and used earlier in development but was fully replaced by OpenStreetMap/Nominatim for both mapping and geocoding.)
- **Live map widget:** ✅ real and live — `flutter_map` + `latlong2`, rendering real OpenStreetMap tiles with markers/heat-circles plotted at actual GPS-stamped transaction coordinates (grouped by place, tap a marker for a visit-count/total-spent summary). Chosen specifically because Galli's official Flutter package (`galli_vector_plugin`) pins `geolocator ^9.0.2`, which hard-conflicts with this app's `geolocator ^14.0.3` — already load-bearing throughout the working, verified permission/geofence flow — whereas `flutter_map` has no such conflict.
- **PDF export:** `pdf` + `printing` packages — real PDF generation and OS share/print sheets, not a mock.
- **Icons:** `flutter_feather_icons` (Feather icon set, as specified in the design system).
- **Other:** `flutter_slidable` (swipe actions), `hive_flutter`.

### Android build gotcha
`flutter_local_notifications` requires **core library desugaring** enabled in `android/app/build.gradle.kts`:
```kotlin
compileOptions {
  sourceCompatibility = JavaVersion.VERSION_17
  targetCompatibility = JavaVersion.VERSION_17
  isCoreLibraryDesugaringEnabled = true
}
```
plus a `coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")` entry in `dependencies {}`. Without this, `flutter run`/`assembleDebug` fails at `:app:checkDebugAarMetadata` — a failure `flutter analyze`/`flutter test` will never catch, only an actual device/emulator build.

## THE CORE FLOW — ACTUAL CURRENT BEHAVIOR

1. On granting location + notification permission (Permission screen), the app starts `geofence_service` and creates **one demo geofence** (100m radius) centered on the user's current position — there's no real "detect nearby commercial locations" logic yet (that would need a Places-style API).
2. On EXIT from that geofence, the app captures the exit coordinates and calls OpenStreetMap's Nominatim reverse-geocoding API for a real place name/area, preferring the actual tagged business/POI name when one exists at that coordinate. If that call fails (offline, timeout, no data for those coordinates), it falls back to a stub description: *"Location near {lat}, {lng}"* / *"Reverse geocoding unavailable right now"* — this fallback is the only placeholder left in an otherwise-real pipeline.
3. A real local notification fires: **"How much did you spend here? You just left a place Kharcha was watching. Tap to log it."**
4. Tapping the notification deep-links (via a top-level `GlobalKey<NavigatorState>`, since this can happen from outside the widget tree) into the Spend Prompt bottom sheet, pre-filled with the stub place info, exit time, and visit duration.
5. User types ONLY the amount, optionally sets type (Personal/Work/Official/Business — Business reveals a client-tag field), payment method (Cash/Digital), and can tap "Splitting with friends?" to compute their own share via a dedicated Split Expense screen before returning to save.
6. Tapping Save writes a real `Transaction` to Hive (`TransactionRepository.add()`), including the real captured GPS coordinates.
7. All screens reading transaction data (Dashboard, History, Map, Insights, Export) read reactively via `ValueListenableBuilder` over the Hive box, merged with a fixed set of realistic **mock/demo transactions** so the app always looks populated even with zero real entries — every mock/real entry pair has a way to tell them apart (`HistoryEntry.isPersisted`), which governs whether Edit/Delete actually mutate Hive or just show a "demo entries can't be edited" message.
8. Everything works fully offline by construction (Hive is local; there's no cloud sync to fall out of).

This app was also verified live on a real Android emulator: both the location and notification OS permission dialogs fire correctly, the geofence service visibly runs (status-bar location icon), and moving the emulator's mock GPS via `adb emu geo fix` produced a real notification that deep-linked correctly with real coordinates.

## DESIGN SYSTEM

**Theme:** Professional fintech dark theme — like Revolut but Nepal-native. Clean, trustworthy, data-forward. No loud colors, no playful illustrations.

**Colors:**
| Token | Hex | Use |
|---|---|---|
| Background | `#0F1117` | all screen backgrounds |
| Surface | `#1C1F2E` | cards, panels |
| Surface Elevated | `#252840` | modals, bottom sheets |
| Primary | `#4F6FFF` | CTAs, active states, highlights |
| Success | `#00C896` | under-budget, positive amounts |
| Danger | `#FF5C5C` | overspend, delete |
| Warning | `#FFB020` | 80% budget alert |
| Text Primary | `#FFFFFF` | |
| Text Secondary | `#9497B0` | |
| Text Muted | `#5A5D72` | |
| Border | `#2A2D40` | |

**Expense-type tag colors:**
- Personal: `#252840` bg / `#9497B0` text
- Work: `#4F6FFF` bg / white text
- Official: `#1A3A5C` bg / `#4F9EFF` text
- Business: `#1A3C2A` bg / `#00C896` text

**Typography** (Inter font, system fallback):
- Display Amount: 40sp / weight 800 (big balance numbers)
- Title Large: 28sp / weight 700
- Title: 20sp / weight 600
- Body: 14sp / weight 400
- Caption: 12sp / weight 400, Text Secondary
- Tag/Label: 11sp / weight 600, uppercase

**Spacing:** base unit 8px (8, 16, 24, 32, 48). **Radius:** cards 16px, buttons 12px, pills 999px, sheets 24px top. **Icons:** Feather icon set.

## APP SCREENS (12 total) — spec + actual current state

Navigation: `SplashScreen` → `OnboardingSlides` (3 slides + permission) → `MainApp` (4-tab bottom nav: Home, Map, History, Profile) with modals for Spend Prompt, Split Expense, Add/Edit Manual Expense, Insights, Export, Budget Setup.

1. **Splash** — "Kharcha" pulse animation, tagline, "Powered by OpenStreetMap" attribution, auto-navigates after 2.5s. ✅ Built as specified.

2. **Onboarding** (3 slides) — map-pin/"Leave a shop, get a nudge"; bell/"One number, that's it"; bar-chart/"See where money goes". Progress dots, Skip, Next/Get Started. ✅ Built as specified.

3. **Permission** — "One permission needed", plain-language geofencing explanation, 3 checkpoints (runs quietly / never shared / works offline), "Allow Location Access" button, "How does this work?" modal. ✅ Built with a **real** permission request (geolocator), loading spinner, and branching for denied/service-disabled/permanently-denied states (the last offers an "Open Settings" action). Copy rule: never say "we track where you go" — always "we send you a nudge."

4. **Home/Dashboard** — greeting + tracking-status pill, All/Personal/Work/Family view toggle, Today's Balance card, color-changing monthly budget bar (blue→yellow at 80%→red at 100%+ with an alert banner), weekly allowance ring chart, category pills, Recent Transactions (real + mock, swipeable Edit/Delete that actually work for real entries), 7-day bar chart, end-of-day card (only after 6 PM). ✅ All sections built and functional. An Insights icon button sits next to the tracking pill.

5. **Spend Prompt Bottom Sheet** (the core screen) — place/area/time/duration/category header, large amount display driven by a **custom dark numeric keypad** (not the system keyboard), Personal/Work/Official/Business type toggle (Business reveals a client-tag field, Work shows a reimbursement note), "Splitting with friends?" link, Cash/Digital toggle, offline banner, Save/"I didn't spend here". ✅ Fully built and real (see Core Flow above).

6. **Map/Heatmap tab** — ✅ real and live: a `flutter_map` OpenStreetMap view with markers and heat-circles plotted at actual GPS-stamped transaction coordinates (grouped by place; tap a marker for a visit-count/total-spent summary; circle size/color scaled by relative spend). Below it, "Today's Route" — a real, reactive, Today/This Week/This Month-filterable list of visited places from Hive.

7. **History tab** — date filter (All/Today/This Week/This Month/**Custom Range**) + type filter (All/Personal/Work/Official/Business), transactions grouped by date with per-group totals, swipe Edit (blue)/Delete (red), tap for a full-metadata detail modal (including a GPS-stamp row when the transaction has real coordinates), inbox empty state. A floating "+" button opens the manual add-expense form. ✅ Fully built; Custom Range uses Flutter's real `showDateRangePicker`, not a stub.

8. **Split Expense** (modal) — total bill (pre-filled from the Spend Prompt's current amount), people stepper (min 2), live "Your share: Rs. X" in large green text, Equal/Custom split toggle, optional per-person name inputs, "Save my share" — which feeds the computed share back into the Spend Prompt sheet as its working amount (a single Save Expense action still does the actual persistence). ✅ Built.

9. **Insights** (modal from Home) — this-week-vs-last-week comparison bars, top-5 locations ranked list with progress bars, a category donut chart (hand-painted via `CustomPainter`, not an external chart package) with a center total, biggest-single-spend card, weekly digest summary. ✅ Built, reading from combined real+mock transactions.

10. **Export** (modal) — date range (This Month/Last Month/Custom, real date-range picker)/group-by (Date/Location/Category/Type)/type filter, a live preview table, **real PDF generation** via the `pdf` package, "Export as PDF" (opens the OS print/save layout) and "Share" (opens the OS share sheet) both backed by an actually-generated PDF document, plus an accountant-hint caption. ✅ Built and functionally real (not mocked).

11. **Budget Setup** (modal) — monthly budget / weekly allowance / optional family budget inputs, alert toggles (80% / exceeded / weekly digest / end-of-day summary), minimum-time-before-prompt stepper (2/5/10 min). The two notification toggles are **real** — they schedule/cancel actual recurring OS notifications via `zonedSchedule`. The monetary inputs are currently **local-only** (no shared observable budget state ties them back into Dashboard's live numbers yet — a known gap, would need turning the budget constants into something reactive).

12. **Profile/Settings tab** — avatar/name/member-since header, streak counter + scrollable badge row (locked badges grayed), and all 7 settings groups from spec:
    - **Tracking:** location/notification toggles, min-time value, Wi-Fi-only-sync toggle (all local-only).
    - **Budget:** navigates to Budget Setup; alert-threshold value (local-only).
    - **Expense Types:** default-type picker, show-toggle-on-prompt switch (local-only).
    - **Currency:** ✅ **fully real** (see below) — primary currency display, a real auto-detect-abroad toggle, and a real manual-override cycle.
    - **Reports:** navigates to Export.
    - **Privacy:** a data-info dialog, and a real "Delete all data" destructive action (confirm dialog → actually clears the Hive box).
    - **About:** version, OpenStreetMap attribution, "Rate app" (stub — no app store listing exists).

### Currency conversion (added as a standalone feature pass)
A `CurrencyController` (`ChangeNotifier` singleton) holds the selected **display** currency (NPR/USD/EUR/GBP/INR) with fixed, offline exchange rates (no live rate API — the app must work offline, and this avoids yet another API-key dependency). Expenses are always **entered and stored in NPR**; only the display formatting converts. The shared `formatRs()` utility reads this controller directly, so every amount shown anywhere in the app respects the current currency automatically, without threading state through each screen — achieved by wrapping the 4-tab navigation root in a `ListenableBuilder` that rebuilds the whole tree on currency change. **Important implementation detail:** the three non-Dashboard tab widgets must NOT be constructed as `const` in that list, or Flutter's `const`-canonicalization will make it skip rebuilding them entirely, silently breaking the reactivity for those tabs. Auto-detect-abroad does a one-shot GPS check against a rough Nepal bounding box and switches to USD if outside it.

## MOCK DATA

Realistic Nepali data throughout — never Lorem Ipsum or generic placeholders.

**Sample transactions:**
```
Bhatbhateni Supermarket · Kupandole, Lalitpur · grocery · Rs. 680 · 2:45 PM · personal · cash
Himalayan Java · Thamel, Kathmandu · cafe · Rs. 320 · 11:20 AM · work · digital
Pathao Ride · Baneshwor → Thamel · transport · Rs. 240 · 9:05 AM · personal · digital
Civil Mall · Sundhara, Kathmandu · shopping · Rs. 1,850 · 5:30 PM · personal · digital
Salesberry · Hattisar, Kathmandu · grocery · Rs. 450 · 1:15 PM · work · digital
Kalimati Vegetable Market · Kalimati, Kathmandu · market · Rs. 360 · 7:30 AM · personal · cash
Roadhouse Cafe · Thamel, Kathmandu · food · Rs. 920 · 8:00 PM · business · clientTag: "Arjun Sharma – ITC Meeting"
```

**Weekly data (Sun→Sat):** 540, 1200, 320, 890, 2100, 1450, 1240 (today).
**Budget:** monthly 15,000 / spent 12,400 / weekly allowance 3,500 → 82.6% used (warning state).
**Streak:** current 6, longest 14. **Badges:** First Log, Week Warrior, Budget Boss (earned); Century Club, Month Master (locked).
**Heatmap spots:** Thamel (high, Rs. 4,200), Bhatbhateni Kupandole (medium-high, Rs. 2,800), Civil Mall (medium, Rs. 1,850), Kalimati Market (low-medium, Rs. 1,360), Hattisar (low, Rs. 900).

## REUSABLE COMPONENTS (as actually built)

`TransactionRow` (+ `ExpenseTypeTag`), `CategoryPill`, `BalanceCard`, `SpendPromptSheet`, `BudgetProgressBar`, `WeeklyRingChart` (custom-painted), `WeeklyBarChart`, `TypeToggle`, `BudgetAlertBanner`, `OfflineBanner`, `NumericKeypad` (custom dark keypad, not system keyboard), `SplitCalculator`, `ExportPreviewTable`. Streak/badges display is inline in Profile rather than a separate extracted widget. Heatmap markers/blobs are inline private widgets in the Map screen rather than a standalone `HeatmapMarker`.

## IMPORTANT COPY RULES

**Never write:** "We track where you go" / "We monitor your location" / "We follow your movements."
**Always write:** "When you leave a shop, we send you a nudge" / "A gentle prompt when you step out" / "Kharcha handles the where — you handle the how much" / "Spend anywhere. Log in seconds."
Framing is always **assistance**, never **surveillance** — the subject is what the user gains, never what the app collects.

## GLOBAL UI RULES

- Every screen: `SafeArea`, background `#0F1117`, dark status bar.
- All amounts: "Rs. 1,240" comma-separated format by default (or the converted+symbol equivalent when a non-NPR display currency is active).
- Cards: bg `#1C1F2E`, radius 16, padding 16. Primary buttons: bg `#4F6FFF`, height 52, radius 12, full width, bold white text.
- Offline-capable by construction: all data is local (Hive); there is no cloud sync to fail.
- `KeyboardAvoidingView`-equivalent handling on all text-input screens.
- No TODO placeholders in UI — every screen renders fully with real data; where a feature is intentionally not implemented (currency-abroad-detection persistence, "Rate app"), it's a clearly-labeled, honest stub — never a silently broken control.

## KNOWN GAPS / HONEST LIMITATIONS (carry these over, don't silently "fix" them without discussion)

1. **No live `GalliMap` widget specifically** — the live map is real (`flutter_map` + OpenStreetMap tiles, see Tech Stack), just not Galli's own map widget, since `galli_vector_plugin` pins `geolocator ^9.0.2` which conflicts with this app's `geolocator ^14.0.3`.
2. **`geofence_service` is a discontinued package** (pub.dev points to `geofencing_api` as the replacement) but still functions correctly as of this build.
3. Budget Setup's monetary fields don't feed back into Dashboard's live budget bar — no shared observable budget state exists yet.
4. "Rate app" and a couple of minor Profile rows are inert stubs (no app store listing exists to link to).
5. No automated widget-test coverage was written for the Split Expense / Insights / Export / Budget Setup screens or the manual add/edit flow specifically — they were verified via static analysis and by not breaking the existing test suite, not via dedicated new tests.
6. Real, non-mocked GPS/notification/permission behavior can only be verified on an actual Android device/emulator — plain `flutter test` widget tests cannot exercise real platform channels, so those tests deliberately stop short of tapping "Allow Location Access" and instead assert on the pure-Flutter UI up to that point.
