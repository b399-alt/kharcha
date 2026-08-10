import 'package:flutter/material.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kharcha2/core/services/transaction_store.dart';
import 'package:kharcha2/features/dashboard/presentation/pages/dashboard_screen.dart';
import 'package:kharcha2/features/geofence/presentation/widgets/spend_prompt_sheet.dart';
import 'package:kharcha2/features/history/presentation/pages/history_screen.dart';
import 'package:kharcha2/main.dart';
import 'package:kharcha2/main_navigation.dart';
import 'package:kharcha2/shared/models/transaction.dart';
import 'package:kharcha2/shared/utils/date_format.dart';
import 'package:kharcha2/shared/widgets/balance_card.dart';

void main() {
  testWidgets(
    'Splash -> onboarding -> login/signup screens render without exceptions',
    (WidgetTester tester) async {
      // Deliberately stops at the Login/Signup screens without submitting
      // either form: submitting calls the real deployed auth backend over
      // the network, which isn't available in the widget-test environment
      // and would hang pumpAndSettle. Tapping "Allow Location Access" on
      // the Permission screen beyond that calls real geolocator /
      // geofence_service / flutter_local_notifications platform channels,
      // same story. Real-device testing covers both paths (see project
      // notes) - this test only covers the pure-Flutter screens.
      await tester.pumpWidget(const KharchaApp());
      expect(tester.takeException(), isNull);

      // Splash auto-navigates to onboarding after 2.5s (no stored session,
      // so tryRestoreSession() resolves well within that window).
      await tester.pump(const Duration(milliseconds: 2600));
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
      expect(find.text('Leave a shop. Get a nudge.'), findsOneWidget);

      // Slide 1 -> 2
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text("One number. That's it."), findsOneWidget);

      // Slide 2 -> 3
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('See where money goes'), findsOneWidget);

      // Slide 3 -> Login screen
      await tester.tap(find.text('Get Started'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.text('Log In'), findsOneWidget);

      // Login -> Sign Up and back, without submitting either form. The
      // redesigned login screen is a scrollable form that can push the
      // footer link below the fold on a short test viewport, so ensure
      // it's actually in view before tapping.
      await tester.ensureVisible(find.text('Sign up'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign up'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Create your account'), findsOneWidget);
      expect(find.text('Sign Up'), findsOneWidget);

      await tester.ensureVisible(find.text('Log in'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Log in'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Welcome back'), findsOneWidget);
    },
  );

  group('MainNavigation (post-permission app shell)', () {
    // TransactionStore is now MongoDB-backed with zero local persistence -
    // there's no real signed-in session in a widget-test environment to
    // authenticate loadForCurrentUser() with, so tests seed the in-memory
    // singleton directly via debugSetTransactions() instead, the same way
    // a real user's history would look once fetched from the server.
    // Re-seeded before EVERY test (not just once) so mutations one test
    // makes to the singleton (e.g. a simulated add) never leak into the
        // next.
    List<Transaction> freshFixtures() {
      final now = DateTime.now();
      DateTime daysAgo(int days) => DateTime(now.year, now.month, now.day - days);

      return [
        Transaction(
          id: 'seed-civil-mall',
          placeName: 'Civil Mall',
          area: 'Sundhara, Kathmandu',
          category: 'shopping',
          amount: 850,
          timeStamp: '5:30 PM',
          expenseType: 'personal',
          paymentMethod: 'digital',
          date: daysAgo(0),
        ),
        Transaction(
          id: 'seed-bhatbhateni',
          placeName: 'Bhatbhateni Supermarket',
          area: 'Kupandole, Lalitpur',
          category: 'grocery',
          amount: 390,
          timeStamp: '2:45 PM',
          expenseType: 'personal',
          paymentMethod: 'cash',
          date: daysAgo(0),
        ),
        Transaction(
          id: 'seed-roadhouse',
          placeName: 'Roadhouse Cafe',
          area: 'Thamel, Kathmandu',
          category: 'food',
          amount: 920,
          timeStamp: '8:00 PM',
          expenseType: 'business',
          paymentMethod: 'digital',
          clientTag: 'Arjun Sharma – ITC Meeting',
          date: daysAgo(1),
        ),
        Transaction(
          id: 'seed-salesberry',
          placeName: 'Salesberry',
          area: 'Hattisar, Kathmandu',
          category: 'grocery',
          amount: 450,
          timeStamp: '1:15 PM',
          expenseType: 'work',
          paymentMethod: 'digital',
          date: daysAgo(1),
        ),
        Transaction(
          id: 'seed-himalayan-java',
          placeName: 'Himalayan Java',
          area: 'Thamel, Kathmandu',
          category: 'food',
          // Deliberately not 320: Roadhouse Cafe (920, category "food") is
          // in the same month whenever daysAgo(1) and daysAgo(3) land in
          // the same calendar month as "today" - 920 + 320 would coincide
          // with the Rs. 1,240 "today" total elsewhere on Dashboard,
          // making `find.text('Rs. 1,240')` ambiguous depending on which
          // date the suite happens to run on.
          amount: 315,
          timeStamp: '11:20 AM',
          expenseType: 'work',
          paymentMethod: 'digital',
          date: daysAgo(3),
        ),
        Transaction(
          id: 'seed-kalimati',
          placeName: 'Kalimati Vegetable Market',
          area: 'Kalimati, Kathmandu',
          category: 'grocery',
          amount: 360,
          timeStamp: '7:30 AM',
          expenseType: 'personal',
          paymentMethod: 'cash',
          date: daysAgo(8),
        ),
        Transaction(
          id: 'seed-pathao',
          placeName: 'Pathao Ride',
          area: 'Baneshwor → Thamel',
          category: 'transport',
          amount: 240,
          timeStamp: '9:05 AM',
          expenseType: 'personal',
          paymentMethod: 'digital',
          date: daysAgo(20),
        ),
      ];
    }

    setUp(() {
      TransactionStore.instance.debugSetTransactions(freshFixtures());
    });

    testWidgets(
      'Dashboard -> spend prompt -> history tab, renders without exceptions',
      (WidgetTester tester) async {
        // Enters the app shell directly (bypassing the real permission
        // request) since Dashboard/History don't depend on it.
        await tester.pumpWidget(
          const MaterialApp(home: MainNavigation()),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        // Scoped to BalanceCard specifically: Dashboard's Category pills
        // can coincidentally show the same amount depending on which
        // fixtures land in "this month" on whatever date the suite runs,
        // which would otherwise make a bare find.text ambiguous.
        expect(
          find.descendant(of: find.byType(BalanceCard), matching: find.text('Rs. 1,240')),
          findsOneWidget,
        );

        final dashboardFinder = find.byType(DashboardScreen);

        // Exercise the view toggle without throwing.
        await tester.tap(
          find.descendant(of: dashboardFinder, matching: find.text('Personal')),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(
          find.descendant(of: dashboardFinder, matching: find.text('Family')),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Scroll down to reach the rest of the dashboard (categories,
        // recent transactions, weekly chart) which sits beyond the initial
        // viewport. Scope to the Dashboard's own scroll view - History's
        // ListView is also mounted (IndexedStack) and would otherwise make
        // this ambiguous.
        // Categories renders its own horizontal ListView (for the pill
        // row), which sits within the outer ListView's cache extent from
        // the first frame - .first narrows this to the outer (vertical)
        // Scrollable, which is what actually needs dragging.
        final dashboardScrollable = find.descendant(
          of: dashboardFinder,
          matching: find.byType(Scrollable),
        ).first;
        await tester.scrollUntilVisible(
          find.text('This week'),
          400,
          scrollable: dashboardScrollable,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Categories'), findsOneWidget);
        expect(find.text('Recent transactions'), findsOneWidget);
        expect(find.text("Family expenses aren't tagged yet."), findsOneWidget);

        // Open the Spend Prompt sheet directly (mirrors what a real geofence
        // exit does via GeofenceManager - Dashboard no longer ships a demo
        // trigger button for this in production) and save an expense
        // through the full amount-entry + type-toggle flow.
        const place = VisitedPlace(
          placeName: 'Nanglo Cafe',
          area: 'Durbar Marg, Kathmandu',
          category: 'food',
          exitTime: '5:42 PM',
          visitMinutes: 18,
        );
        final resultFuture = showSpendPromptSheet(
          tester.element(dashboardFinder),
          place: place,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Nanglo Cafe'), findsOneWidget);
        expect(find.text('How much did you spend here?'), findsOneWidget);

        final sheetFinder = find.byKey(const Key('spendPromptSheetRoot'));

        // The Type Toggle is visible without scrolling; select it before
        // scrolling down to the keypad (which would carry it out of view).
        // "Business" also appears in History's type filter row (mounted via
        // IndexedStack), so scope the tap to the sheet specifically.
        await tester.tap(
          find.descendant(of: sheetFinder, matching: find.text('Business')),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(TextField), findsOneWidget);
        expect(
          find.text('Included in your reimbursement report'),
          findsNothing,
        );

        // The keypad sits below the fold of the sheet's inner scroll view.
        final sheetScrollable = find.ancestor(
          of: find.text('How much did you spend here?'),
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(
          find.text('1'),
          200,
          scrollable: sheetScrollable,
        );
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('1'));
        await tester.pump();
        await tester.tap(find.text('2'));
        await tester.pump();
        await tester.tap(find.text('0'));
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('120'), findsOneWidget);

        // Tapping Save Expense pops the sheet with a SpendPromptResult. In
        // production that result is persisted by whatever opened the sheet
        // (GeofenceManager for a real geofence exit, over the network). No
        // real session exists in this test environment, so simulate a
        // successful save directly on the in-memory store instead of going
        // through TransactionStore.add() (which would throw - there's no
        // auth token to send).
        await tester.tap(find.text('Save Expense'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('How much did you spend here?'), findsNothing);

        final result = await resultFuture;
        expect(result, isNotNull);
        expect(result!.amount, 120);

        final now = DateTime.now();
        TransactionStore.instance.debugSetTransactions([
          ...TransactionStore.instance.transactions,
          Transaction(
            id: now.millisecondsSinceEpoch.toString(),
            placeName: place.placeName,
            area: place.area,
            category: place.category,
            amount: result.amount,
            timeStamp: formatTime12h(now),
            expenseType: result.expenseType,
            paymentMethod: result.paymentMethod,
            clientTag: result.clientTag,
            date: now,
          ),
        ]);
        await tester.pump();

        // Switch to the History tab and confirm the just-saved expense
        // shows up (proves TransactionStore's ChangeNotifier wiring is
        // real, not mock). "History" also appears as the screen's own
        // title once its tab is mounted, so scope the tap to the nav bar.
        final navBar = find.byKey(const Key('mainBottomNavBar'));
        await tester.tap(
          find.descendant(of: navBar, matching: find.text('History')),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Today'), findsWidgets);
        expect(find.text('Yesterday'), findsOneWidget);
        expect(find.text('Nanglo Cafe'), findsOneWidget);

        final historyFinder = find.byType(HistoryScreen);

        await tester.tap(
          find.descendant(of: historyFinder, matching: find.text('Business')),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Roadhouse Cafe'), findsOneWidget);
        expect(find.text('Civil Mall'), findsNothing);

        await tester.tap(find.text('Roadhouse Cafe'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Arjun Sharma – ITC Meeting'), findsOneWidget);

        // Dismiss the detail modal by tapping the barrier outside the sheet.
        await tester.tapAt(const Offset(20, 20));
        await tester.pumpAndSettle();
        expect(find.text('Arjun Sharma – ITC Meeting'), findsNothing);

        await tester.tap(
          find.descendant(of: historyFinder, matching: find.text('All Types')),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Swiping to delete without a real signed-in session hits the
        // "not logged in" guard in TransactionStore.delete() - History
        // catches that TransactionException and surfaces a SnackBar
        // rather than crashing, and the entry stays since nothing was
        // actually deleted server-side. This proves the failure path is
        // handled gracefully; the success path is covered by the real
        // two-account isolation test run against the live backend (see
        // server/routes/transactions.js).
        final roadhouseRow = find.ancestor(
          of: find.text('Roadhouse Cafe'),
          matching: find.byType(Slidable),
        );
        await tester.drag(roadhouseRow, const Offset(-300, 0));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('Roadhouse Cafe'), findsOneWidget);
      },
    );

    testWidgets('Map tab and Profile tab render and respond to interaction', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(const MaterialApp(home: MainNavigation()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final navBar = find.byKey(const Key('mainBottomNavBar'));

      // --- Map tab ---
      await tester.tap(find.descendant(of: navBar, matching: find.text('Map')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Map & Heatmap'), findsOneWidget);
      expect(find.text("Today's Route"), findsOneWidget);

      await tester.tap(find.text('This Week'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // --- Profile tab ---
      await tester.tap(
        find.descendant(of: navBar, matching: find.text('Profile')),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // No auth session in this test (MainNavigation is pumped directly,
      // bypassing Login/Signup), so Profile falls back to its "not signed
      // in" display rather than a real user's name.
      expect(find.text('Guest'), findsOneWidget);
      // Streak display and Badges section were both removed (user
      // feedback: neither is the point of the app).
      expect(find.text('Badges'), findsNothing);

      // Toggle a switch. The first one is "Location tracking", which is
      // wired to the real GeofenceManager now rather than a local bool -
      // so with no location platform available under flutter_test it
      // reports the failure instead of silently flipping to "on" and
      // claiming to be tracking.
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester.widget<Switch>(find.byType(Switch).first).value,
        isFalse,
        reason: 'tracking should not read as on when it failed to start',
      );

      // Drain that error SnackBar before continuing: ScaffoldMessenger
      // queues rather than replaces, so anything shown later in this test
      // would sit behind it for four seconds and never be found.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // The settings groups sit below the fold of Profile's ListView.
      // scrollUntilVisible's `scrollable` finder needs to resolve to
      // exactly one Scrollable, but Profile has a second (horizontal,
      // badges row) Scrollable nested inside the same key's subtree, which
      // trips it up either way (ambiguous, or empty depending on how it's
      // scoped) - drag the ListView directly instead, which only needs its
      // own key and doesn't care how many Scrollables are nested inside.
      final profileList = find.byKey(const Key('profileScrollView'));

      // Scroll down enough to reveal the TRACKING section.
      await tester.drag(profileList, const Offset(0, -260));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // "Minimum time before prompt" shows the real per-account setting
      // (defaulting to 5 min with no session, as here) rather than the
      // local counter it used to cycle. Since it now saves to the server
      // against the signed-in user, tapping it with no session must say so
      // instead of optimistically showing a value that was never stored.
      expect(find.text('5 min'), findsOneWidget);
      await tester.tap(find.text('5 min'));
      // Bounded pumps, not pumpAndSettle: settling would run virtual time
      // past the SnackBar's own auto-dismiss timer, so it would already be
      // gone by the time it's asserted on.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      expect(find.text('5 min'), findsOneWidget);
      expect(find.text('Sign in to change this setting.'), findsOneWidget);

      // Let it dismiss so it can't sit over the rows tapped further down.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Scroll further down to reveal the PRIVACY section.
      await tester.drag(profileList, const Offset(0, -700));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Data-info dialog opens and dismisses cleanly.
      await tester.tap(find.text('What data we store'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Your data'), findsOneWidget);
      await tester.tap(find.text('Got it'));
      await tester.pumpAndSettle();
      expect(find.text('Your data'), findsNothing);

      // Delete-all-data confirmation: cancel path leaves data untouched.
      await tester.tap(find.text('Delete all data'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Delete all data?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Delete all data?'), findsNothing);
    });

    testWidgets(
      'Currency manual override converts amounts app-wide, not just on Profile',
      (WidgetTester tester) async {
        await tester.pumpWidget(const MaterialApp(home: MainNavigation()));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Starts in NPR - Dashboard's today total is the two seeded
        // today-dated fixtures (Rs. 850 + Rs. 390 = Rs. 1,240) before any
        // currency change. Scoped to BalanceCard: Category pills can
        // coincidentally show the same amount depending on which fixtures
        // land in "this month" on whatever date the suite runs.
        expect(
          find.descendant(of: find.byType(BalanceCard), matching: find.text('Rs. 1,240')),
          findsOneWidget,
        );

        final navBar = find.byKey(const Key('mainBottomNavBar'));
        await tester.tap(
          find.descendant(of: navBar, matching: find.text('Profile')),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // "Manual override" (CURRENCY section) sits below TRACKING/BUDGET/
        // EXPENSE TYPES; drag the keyed ListView directly rather than
        // scrollUntilVisible (see the nested-Scrollable note above).
        final profileList = find.byKey(const Key('profileScrollView'));
        await tester.drag(profileList, const Offset(0, -550));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        // "NPR" appears twice at this point: the static "Primary currency"
        // row and the "Manual override" row's current value - tap the
        // latter's own InkWell rather than the ambiguous "NPR" text.
        expect(find.text('NPR'), findsNWidgets(2));

        // Cycles NPR -> USD (first entry in kCurrencies after NPR).
        await tester.tap(
          find.ancestor(
            of: find.text('Manual override'),
            matching: find.byType(InkWell),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('USD'), findsOneWidget);

        // Switch back to the Dashboard tab and confirm the SAME underlying
        // Rs. 1,240 now renders converted to USD - proving the change
        // propagates app-wide (via MainNavigation's ListenableBuilder),
        // not just on the Profile screen that made it.
        await tester.tap(
          find.descendant(of: navBar, matching: find.text('Home')),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Rs. 1,240'), findsNothing);
        // 1240 NPR * (1/133.5) ≈ 9.29 -> rounds to 9. Scoped to
        // BalanceCard: another category total could coincidentally
        // convert to the same rounded dollar amount.
        expect(
          find.descendant(of: find.byType(BalanceCard), matching: find.text(r'$9')),
          findsOneWidget,
        );
      },
    );
  });
}
