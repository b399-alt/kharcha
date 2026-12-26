import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'core/constants/colors.dart';
import 'core/constants/typography.dart';
import 'core/navigation/app_navigator.dart';
import 'core/services/currency_service.dart';
import 'core/services/transaction_store.dart';
import 'features/dashboard/presentation/pages/dashboard_screen.dart';
import 'features/geofence/data/geofence_manager.dart';
import 'features/history/presentation/pages/history_screen.dart';
import 'features/profile/presentation/pages/profile_screen.dart';

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation>
    with WidgetsBindingObserver {
  int _selectedIndex = 0;
  // Tracks tabs in visit order so the Android back gesture/button steps
  // back through actual navigation history (e.g. Home -> History -> Profile,
  // back goes to History, back again goes to Home) instead of always
  // landing on Home or - worse, since tab switches don't push routes onto
  // the Navigator - immediately minimizing the app from any non-Home tab.
  final List<int> _tabHistory = [0];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // If a notification tap is what launched the app, this is the first
    // point where there's actually somewhere to show the Spend Prompt -
    // GeofenceManager.start() runs back on Splash, before any of this
    // exists. Both entry paths (Splash auto-resume and the Permission
    // screen) end up here, so this covers them equally.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      GeofenceManager.instance.flushPendingLaunchTap(appNavigatorKey);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        TransactionStore.instance.isLoaded) {
      unawaited(TransactionStore.instance.loadForCurrentUser());
    }
  }

  void _selectTab(int index) {
    if (index == _selectedIndex) return;
    setState(() {
      _selectedIndex = index;
      _tabHistory
        ..remove(index)
        ..add(index);
    });
  }

  void _goToHistory() => _selectTab(1);

  /// Returns true if it handled the back navigation itself (stepped to the
  /// previous tab); false means there's nowhere left to go, so the system
  /// should handle it as normal (exit/minimize).
  bool _handleBack() {
    if (_tabHistory.length <= 1) return false;
    _tabHistory.removeLast();
    setState(() => _selectedIndex = _tabHistory.last);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    // Amounts are formatted via formatRs(), which reads the currently
    // selected display currency directly - there's no provider/riverpod in
    // this project to make that reactive on its own. Rebuilding this whole
    // subtree whenever the currency changes is the simplest way to refresh
    // every amount shown across all four tabs without threading a listener
    // through each screen individually. IndexedStack still preserves each
    // tab's own scroll position/local state across these rebuilds since the
    // widget types stay the same at each position.
    return PopScope(
      canPop: _tabHistory.length <= 1,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBack();
      },
      child: ListenableBuilder(
        listenable: CurrencyController.instance,
        builder: (context, _) => _buildScaffold(),
      ),
    );
  }

  Widget _buildScaffold() {
    // None of these are `const`: MainNavigation rebuilds this list whenever
    // CurrencyController notifies (see build() above), and a `const`
    // widget is canonicalized/identical across rebuilds, which makes
    // Flutter skip rebuilding it entirely - defeating the point of
    // refreshing amounts on currency change.
    final pages = [
      DashboardScreen(onSeeAllTransactions: _goToHistory),
      // ignore: prefer_const_constructors
      HistoryScreen(),
      // ignore: prefer_const_constructors
      ProfileScreen(),
    ];

    return Scaffold(
      backgroundColor: KharchaColors.background,
      body: IndexedStack(index: _selectedIndex, children: pages),
      bottomNavigationBar: Container(
        key: const Key('mainBottomNavBar'),
        decoration: const BoxDecoration(color: KharchaColors.background),
        child: SafeArea(
          child: SizedBox(
            height: 72,
            child: Row(
              children: [
                _NavItem(
                  icon: FeatherIcons.home,
                  label: 'Home',
                  selected: _selectedIndex == 0,
                  onTap: () => _selectTab(0),
                ),
                _NavItem(
                  icon: FeatherIcons.list,
                  label: 'History',
                  selected: _selectedIndex == 1,
                  onTap: () => _selectTab(1),
                ),
                _NavItem(
                  icon: FeatherIcons.user,
                  label: 'Profile',
                  selected: _selectedIndex == 2,
                  onTap: () => _selectTab(2),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? KharchaColors.primary : KharchaColors.textMuted;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                width: selected ? 28 : 0,
                height: 2,
                margin: const EdgeInsets.only(bottom: 3),
                decoration: BoxDecoration(
                  color: KharchaColors.primary,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              AnimatedScale(
                scale: selected ? 1 : 0.94,
                duration: const Duration(milliseconds: 180),
                child: Icon(icon, size: 19, color: color),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: KharchaTypography.caption.copyWith(
                  color: color,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
