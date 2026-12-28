import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../core/services/auth_service.dart';
import '../../../../core/services/currency_service.dart';
import '../../../../core/services/local_expense_store.dart';
import '../../../../core/services/location_permission_service.dart';
import '../../../../core/services/sync_policy.dart';
import '../../../../core/services/transaction_store.dart';
import '../../../../shared/utils/date_format.dart';
import '../../../../shared/utils/format.dart';
import '../../../../shared/utils/privacy_policy.dart';
import '../../../../shared/widgets/user_avatar.dart';
import '../../../auth_onboarding/presentation/pages/splash_screen.dart';
import '../../../budget/presentation/pages/budget_setup_screen.dart';
import '../../../geofence/data/geofence_manager.dart';
import '../../../geofence/presentation/location_tracking_toggle.dart';
import '../../../reports/presentation/pages/export_screen.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/services/guest_data.dart';
import '../../../auth_onboarding/presentation/pages/login_screen.dart';
import '../../../auth_onboarding/presentation/widgets/guest_data_prompt.dart';
import 'edit_profile_screen.dart';

/// Must stay in step with the server's `minDwellMinutes` enum and Budget
/// Setup's own options - this is the same stored setting, shown twice.
const _minDwellMinuteOptions = [2, 5, 10];
const _alertThresholdPercents = [70, 80, 90];
const _defaultTypeOptions = ['Personal', 'Work', 'Business', 'Family'];

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String _version = '–';
  bool _notifications = true;
  bool _wifiOnlySync = false;
  bool _showTypeToggleOnPrompt = true;
  int _defaultTypeIndex = 0;
  bool _isSavingAlertThreshold = false;
  bool _isSavingMinDwell = false;
  bool _isLoggingOutAll = false;
  bool _isDeletingAccount = false;

  /// Expenses recorded without an account and not added to this one.
  int _guestExpenses = 0;

  bool get _isGuest => AuthController.instance.isGuest;

  @override
  void initState() {
    super.initState();
    _loadLocalSettings();
    _loadVersion();
    _countGuestExpenses();
  }

  Future<void> _countGuestExpenses() async {
    final user = AuthController.instance.currentUser;
    if (user == null || user.isGuest) return;
    try {
      final count = (await GuestData.read()).expenseCount;
      if (mounted) setState(() => _guestExpenses = count);
    } catch (_) {
      // The row simply isn't offered.
    }
  }

  Future<void> _addGuestExpenses() async {
    await offerGuestData(context);
    if (!mounted) return;
    setState(() {});
    await _countGuestExpenses();
  }

  Future<void> _loadLocalSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _notifications = prefs.getBool('kharcha_notifications') ?? true;
      _wifiOnlySync = prefs.getBool(wifiOnlySyncKey) ?? false;
      _showTypeToggleOnPrompt =
          prefs.getBool('kharcha_show_prompt_type_toggle') ?? true;
      _defaultTypeIndex = prefs.getInt('kharcha_default_expense_type') ?? 0;
      if (_defaultTypeIndex < 0 ||
          _defaultTypeIndex >= _defaultTypeOptions.length) {
        _defaultTypeIndex = 0;
      }
    });
  }

  /// Reflects and drives the real watcher. This row used to be a local
  /// bool that did nothing, so switching it "off" left tracking running
  /// and switching it back "on" fixed nothing if tracking had never
  /// started in the first place.
  Future<void> _setLocationTracking(bool enabled) async {
    await setLocationTracking(context, enabled);
    if (mounted) setState(() {});
  }

  /// Cycles the real per-account dwell threshold, the same value Budget
  /// Setup edits. This row previously cycled a local int that nothing read,
  /// so it displayed a number unrelated to the setting actually in force
  /// and changing it had no effect on when prompts fire.
  Future<void> _cycleMinDwell() async {
    // These preferences live on the server against the signed-in account,
    // so with no session there is nowhere to save them - better to say so
    // than to spin on a request that can only fail.
    final user = AuthController.instance.currentUser;
    if (user == null) {
      _showSignInRequired();
      return;
    }

    final currentIndex = _minDwellMinuteOptions.indexOf(user.minDwellMinutes);
    final next =
        _minDwellMinuteOptions[((currentIndex < 0 ? 0 : currentIndex) + 1) %
            _minDwellMinuteOptions.length];

    setState(() => _isSavingMinDwell = true);
    try {
      // /api/auth/budget is the endpoint that owns these tracking
      // preferences, so the current budget goes along unchanged rather
      // than being edited here - same call Budget Setup makes.
      await AuthController.instance.updateBudget(
        user.monthlyBudget,
        minDwellMinutes: next,
      );
      GeofenceManager.instance.setDwellMinutes(next);
    } on AuthException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _isSavingMinDwell = false);
    }
  }

  void _showSignInRequired() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Sign in to change this setting.')),
    );
  }

  Future<void> _cycleAlertThreshold() async {
    final user = AuthController.instance.currentUser;
    if (user == null) {
      _showSignInRequired();
      return;
    }

    final currentIndex = _alertThresholdPercents.indexOf(
      user.alertThresholdPercent,
    );
    final next =
        _alertThresholdPercents[((currentIndex < 0 ? 0 : currentIndex) + 1) %
            _alertThresholdPercents.length];

    setState(() => _isSavingAlertThreshold = true);
    try {
      await AuthController.instance.updateAlertThreshold(next);
    } on AuthException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _isSavingAlertThreshold = false);
    }
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) setState(() => _version = info.version);
    } catch (_) {
      // The row shows a dash instead.
    }
  }

  /// Turning notifications on also needs Android's own permission.
  Future<void> _setNotifications(bool enabled) async {
    String? problem;
    var allowed = true;
    try {
      await NotificationService.instance.setNotificationsEnabled(enabled);
      if (enabled) {
        allowed = await NotificationService.instance.notificationsEnabled;
      }
      if (mounted) setState(() => _notifications = enabled);
    } catch (_) {
      problem = "Couldn't change notifications. Try again.";
    }
    if (!allowed) problem = 'Android is blocking notifications from Kharcha.';
    if (problem == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(problem),
        persist: false,
        action: allowed
            ? null
            : SnackBarAction(
                label: 'Settings',
                onPressed: () => LocationPermissionService().openSettings(),
              ),
      ),
    );
  }

  Future<void> _setWifiOnlySync(bool enabled) async {
    await SyncPolicy.setWifiOnly(enabled);
    if (mounted) setState(() => _wifiOnlySync = enabled);
    if (!enabled) unawaited(TransactionStore.instance.syncPending());
  }

  Future<void> _uploadNow() async {
    if (TransactionStore.instance.pendingCount == 0) return;
    final messenger = ScaffoldMessenger.of(context);
    final allowed = await SyncPolicy.canSync();
    if (allowed) await TransactionStore.instance.syncPending();
    final left = TransactionStore.instance.pendingCount;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          !allowed
              ? 'Waiting for Wi-Fi, as set above.'
              : left == 0
              ? 'Everything is uploaded.'
              : TransactionStore.instance.hasAccountProblem
              ? TransactionStore.accountProblemMessage
              : '$left still waiting. They are safe on this phone.',
        ),
      ),
    );
  }

  Future<void> _rateApp() async {
    var opened = false;
    try {
      final package = (await PackageInfo.fromPlatform()).packageName;
      for (final uri in [
        Uri.parse('market://details?id=$package'),
        Uri.https('play.google.com', '/store/apps/details', {'id': package}),
      ]) {
        try {
          opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
        } catch (_) {
          // No Play Store app: fall through to the website.
        }
        if (opened) return;
      }
    } catch (_) {
      // Reported below.
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Couldn't open the Play Store.")),
    );
  }

  void _showDataInfo() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: KharchaColors.surfaceElevated,
        title: const Text('Your data', style: KharchaTypography.title),
        content: Text(
          _isGuest
              ? 'Everything is stored only on this phone: your expenses, the '
                    'places you visited, and your settings. None of it is sent '
                    'to Kharcha. Uninstalling the app or losing this phone '
                    'deletes it for good.\n\n'
                    'If you log in, we ask before adding it to your account.'
              : 'Expenses are stored on your account. A copy, and any changes still '
                    'waiting to upload, are kept in private storage on this phone. When a stop is confirmed, '
                    'its coordinates are sent to the Kharcha server, which forwards '
                    'them over HTTPS to OpenStreetMap Nominatim to look up the place '
                    'name. If you save the expense, its place and coordinates are '
                    'stored with your account.',
          style: KharchaTypography.body.copyWith(
            color: KharchaColors.textSecondary,
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteAllData() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: KharchaColors.surfaceElevated,
        title: const Text('Delete all data?', style: KharchaTypography.title),
        content: Text(
          'This permanently deletes every expense saved '
          '${_isGuest ? 'on this phone' : 'on your account'}. '
          'This cannot be undone.',
          style: KharchaTypography.body.copyWith(
            color: KharchaColors.textSecondary,
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(
              'Delete',
              style: TextStyle(color: KharchaColors.danger),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    // Immediate feedback that the tap registered - without this, a slow
    // request (e.g. the free-tier backend waking from idle sleep) looks
    // identical to the app having frozen, with nothing on screen for
    // however long the network call takes.
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Deleting all data…')));

    try {
      await TransactionStore.instance.deleteAll();
    } on TransactionException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('All saved expenses were deleted.')),
    );
  }

  /// Removes the account's downloaded data from this phone. Unsent changes
  /// are kept unless the account itself is gone.
  Future<void> _clearDevice(String? userId, {bool everything = false}) async {
    TransactionStore.instance.clear();
    if (userId == null) return;
    try {
      final local = LocalExpenseStore.instance;
      await (everything ? local.clearAll(userId) : local.clearCache(userId));
    } catch (error) {
      debugPrint('Could not clear stored expenses: ${error.runtimeType}');
    }
  }

  Future<void> _confirmDeleteAccount() async {
    final passwordController = TextEditingController();
    String? passwordError;
    String? currentPassword;
    try {
      currentPassword = await showDialog<String>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            backgroundColor: KharchaColors.surfaceElevated,
            title: const Text(
              'Delete your account?',
              style: KharchaTypography.title,
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'This permanently deletes your account, expenses, profile, '
                  'and signed-in sessions. This cannot be undone.',
                  style: KharchaTypography.body.copyWith(
                    color: KharchaColors.textSecondary,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: passwordController,
                  obscureText: true,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: 'Current password',
                    errorText: passwordError,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () {
                  if (passwordController.text.isEmpty) {
                    setDialogState(
                      () => passwordError = 'Enter your password to confirm.',
                    );
                    return;
                  }
                  Navigator.of(dialogContext).pop(passwordController.text);
                },
                child: const Text(
                  'Delete account',
                  style: TextStyle(color: KharchaColors.danger),
                ),
              ),
            ],
          ),
        ),
      );
    } finally {
      passwordController.dispose();
    }

    if (currentPassword == null || !mounted) return;
    setState(() => _isDeletingAccount = true);
    final userId = AuthController.instance.currentUser?.id;
    try {
      await AuthController.instance.deleteAccount(
        currentPassword: currentPassword,
      );
      try {
        await GeofenceManager.instance.stop();
      } catch (error) {
        debugPrint(
          'Could not stop location tracking after account deletion: $error',
        );
      }
      await _clearDevice(userId, everything: true);
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const SplashScreen()),
        (route) => false,
      );
    } on AuthException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _isDeletingAccount = false);
    }
  }

  Future<void> _confirmLogOut() async {
    // Give waiting changes a chance to upload before signing out.
    if (TransactionStore.instance.pendingCount > 0) {
      await TransactionStore.instance.syncPending().timeout(
        const Duration(seconds: 5),
        onTimeout: () => false,
      );
      if (!mounted) return;
    }
    final waiting = TransactionStore.instance.pendingCount;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: KharchaColors.surfaceElevated,
        title: const Text('Log out?', style: KharchaTypography.title),
        content: Text(
          'Location tracking will stop. Your saved expenses remain in your '
          'account and will be here when you sign back in.'
          '${waiting == 0 ? '' : '\n\n$waiting not uploaded yet. They stay on '
                    'this phone and upload when you sign back in here.'}',
          style: KharchaTypography.body.copyWith(
            color: KharchaColors.textSecondary,
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(
              'Log out',
              style: TextStyle(color: KharchaColors.danger),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await GeofenceManager.instance.stop();
    } catch (_) {
      // Nothing was running (e.g. permission was never granted) - fine.
    }

    final userId = AuthController.instance.currentUser?.id;
    await AuthController.instance.logOut();
    await _clearDevice(userId);

    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const SplashScreen()),
      (route) => false,
    );
  }

  Future<void> _confirmLogOutAllDevices() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: KharchaColors.surfaceElevated,
        title: const Text(
          'Log out everywhere?',
          style: KharchaTypography.title,
        ),
        content: Text(
          'This revokes every signed-in session for your account, including '
          'this device. You will need to sign in again.',
          style: KharchaTypography.body.copyWith(
            color: KharchaColors.textSecondary,
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(
              'Log out everywhere',
              style: TextStyle(color: KharchaColors.danger),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    setState(() => _isLoggingOutAll = true);
    try {
      await GeofenceManager.instance.stop();
    } catch (_) {
      // Tracking may not have been running.
    }

    String? errorMessage;
    final userId = AuthController.instance.currentUser?.id;
    try {
      await AuthController.instance.logOutAllDevices();
    } catch (error) {
      errorMessage = error is AuthException
          ? error.message
          : 'Could not confirm revocation on the server.';
    }
    await _clearDevice(userId);

    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const SplashScreen()),
      (route) => false,
    );
    if (errorMessage != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(errorMessage)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KharchaColors.background,
      body: SafeArea(
        child: ListView(
          key: const Key('profileScrollView'),
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 36),
          children: [
            _buildHeader(),
            const SizedBox(height: 24),
            _buildSection('TRACKING', [
              _toggleRow(
                FeatherIcons.mapPin,
                'Location tracking',
                GeofenceManager.instance.isTracking,
                _setLocationTracking,
              ),
              _toggleRow(
                FeatherIcons.bell,
                'Notifications',
                _notifications,
                _setNotifications,
              ),
              _valueRow(
                FeatherIcons.clock,
                'Minimum time before prompt',
                _isSavingMinDwell
                    ? 'Saving…'
                    : '${AuthController.instance.currentUser?.minDwellMinutes ?? 5} min',
                _isSavingMinDwell ? () {} : _cycleMinDwell,
              ),
              if (!_isGuest) ...[
                _toggleRow(
                  FeatherIcons.wifiOff,
                  'Sync only on Wi-Fi',
                  _wifiOnlySync,
                  _setWifiOnlySync,
                ),
                ListenableBuilder(
                  listenable: TransactionStore.instance,
                  builder: (context, _) => _valueRow(
                    FeatherIcons.uploadCloud,
                    'Waiting to upload',
                    TransactionStore.instance.isSyncing
                        ? 'Uploading…'
                        : '${TransactionStore.instance.pendingCount}',
                    _uploadNow,
                  ),
                ),
              ],
            ]),
            _buildSection('BUDGET', [
              _valueRow(
                FeatherIcons.dollarSign,
                'Monthly budget',
                (AuthController.instance.currentUser?.monthlyBudget ?? 0) == 0
                    ? 'Not set'
                    : formatRs(
                        AuthController.instance.currentUser!.monthlyBudget,
                      ),
                () async {
                  final changed = await showBudgetSetupScreen(context);
                  if (changed && mounted) setState(() {});
                },
              ),
              _valueRow(
                FeatherIcons.alertTriangle,
                'Alert threshold',
                _isSavingAlertThreshold
                    ? 'Saving…'
                    : '${AuthController.instance.currentUser?.alertThresholdPercent ?? 80}%',
                _isSavingAlertThreshold ? () {} : _cycleAlertThreshold,
              ),
            ]),
            _buildSection('EXPENSE TYPES', [
              _valueRow(
                FeatherIcons.tag,
                'Default type',
                _defaultTypeOptions[_defaultTypeIndex],
                () async {
                  final next =
                      (_defaultTypeIndex + 1) % _defaultTypeOptions.length;
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setInt('kharcha_default_expense_type', next);
                  if (mounted) setState(() => _defaultTypeIndex = next);
                },
              ),
              _toggleRow(
                FeatherIcons.toggleRight,
                'Show type toggle on prompt',
                _showTypeToggleOnPrompt,
                (v) async {
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setBool('kharcha_show_prompt_type_toggle', v);
                  if (mounted) setState(() => _showTypeToggleOnPrompt = v);
                },
              ),
            ]),
            _buildSection('CURRENCY', [
              const _StaticRow(
                icon: FeatherIcons.dollarSign,
                label: 'Primary currency',
                value: 'NPR',
              ),
              _toggleRow(
                FeatherIcons.globe,
                CurrencyController.instance.isDetecting
                    ? 'Auto-detect currency abroad (checking…)'
                    : 'Auto-detect currency abroad',
                CurrencyController.instance.autoDetectAbroad,
                (v) => CurrencyController.instance.setAutoDetectAbroad(v),
              ),
              _valueRow(
                FeatherIcons.repeat,
                CurrencyController.instance.autoDetectAbroad
                    ? 'Manual override (off while auto-detecting)'
                    : 'Manual override',
                CurrencyController.instance.currency,
                CurrencyController.instance.autoDetectAbroad
                    ? () => ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Turn off auto-detect to choose a currency manually.',
                          ),
                        ),
                      )
                    : () {
                        final codes = kCurrencies.keys.toList();
                        final next =
                            codes[(codes.indexOf(
                                      CurrencyController.instance.currency,
                                    ) +
                                    1) %
                                codes.length];
                        CurrencyController.instance.setCurrency(next);
                      },
              ),
            ]),
            _buildSection('REPORTS', [
              _navRow(
                FeatherIcons.download,
                'Export your expenses',
                () => showExportScreen(context),
              ),
              _navRow(
                FeatherIcons.share2,
                'Share business expenses',
                () => showExportScreen(context, initialTypeFilter: 'Business'),
              ),
            ]),
            _buildSection('PRIVACY', [
              _navRow(
                FeatherIcons.shield,
                'Privacy Policy',
                () => openPrivacyPolicy(context),
              ),
              _navRow(FeatherIcons.info, 'What data we store', _showDataInfo),
              _navRow(
                FeatherIcons.trash2,
                'Delete all data',
                _confirmDeleteAllData,
                danger: true,
              ),
            ]),
            _buildSection('ABOUT', [
              _StaticRow(
                icon: FeatherIcons.fileText,
                label: 'Version',
                value: _version,
              ),
              const _StaticRow(
                icon: FeatherIcons.map,
                label: 'Maps & location data',
                value: 'Powered by OpenStreetMap',
              ),
              _navRow(FeatherIcons.star, 'Rate the app', _rateApp),
            ]),
            if (_isGuest)
              _buildSection('ACCOUNT', [
                _navRow(
                  FeatherIcons.userPlus,
                  'Create a free account',
                  () => openSignUp(context),
                ),
                _navRow(FeatherIcons.logIn, 'Log in', () => openLogin(context)),
              ])
            else
              _buildSection('ACCOUNT', [
                if (_guestExpenses > 0)
                  _navRow(
                    FeatherIcons.plusCircle,
                    'Add ${expensesLabel(_guestExpenses)} from this phone',
                    _addGuestExpenses,
                  ),
                if (AuthController.instance.currentUser != null)
                  _navRow(
                    FeatherIcons.trash2,
                    _isDeletingAccount ? 'Deleting account…' : 'Delete account',
                    _isDeletingAccount ? () {} : _confirmDeleteAccount,
                    danger: true,
                  ),
                _navRow(
                  FeatherIcons.logOut,
                  'Log out',
                  _confirmLogOut,
                  danger: true,
                ),
                _navRow(
                  FeatherIcons.logOut,
                  _isLoggingOutAll
                      ? 'Revoking sessions…'
                      : 'Log out everywhere',
                  _isLoggingOutAll ? () {} : _confirmLogOutAllDevices,
                  danger: true,
                ),
              ]),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final user = AuthController.instance.currentUser;
    final name = user?.name ?? 'Guest';
    final memberSince = _isGuest
        ? 'Expenses are only on this phone'
        : user != null
        ? 'Member since ${kMonthNames[user.createdAt.month - 1]} ${user.createdAt.year}'
        : 'Not signed in';
    final photoBase64 = user?.photoBase64;

    final row = Row(
      children: [
        UserAvatar(name: name, photoBase64: photoBase64, size: 64),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: KharchaTypography.title),
              const SizedBox(height: 2),
              Text(memberSince, style: KharchaTypography.caption),
            ],
          ),
        ),
        if (user != null && !user.isGuest)
          const Icon(
            FeatherIcons.chevronRight,
            size: 18,
            color: KharchaColors.textMuted,
          ),
      ],
    );

    if (user == null || user.isGuest) return row;

    return InkWell(
      onTap: () async {
        await showEditProfileScreen(context);
        if (mounted) setState(() {});
      },
      borderRadius: BorderRadius.circular(16),
      child: row,
    );
  }

  Widget _buildSection(String title, List<Widget> rows) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8, left: 4),
            child: Text(title, style: KharchaTypography.tagLabel),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Column(
              children: [
                for (var index = 0; index < rows.length; index++) ...[
                  if (index > 0)
                    const Divider(
                      height: 1,
                      indent: 30,
                      color: KharchaColors.outlineVariant,
                    ),
                  rows[index],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _toggleRow(
    IconData icon,
    String label,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    return _RowShell(
      icon: icon,
      label: label,
      trailing: Switch(
        value: value,
        onChanged: onChanged,
        activeTrackColor: KharchaColors.primary,
      ),
    );
  }

  Widget _valueRow(
    IconData icon,
    String label,
    String value,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: onTap,
      child: _RowShell(
        icon: icon,
        label: label,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(value, style: KharchaTypography.caption),
            const SizedBox(width: 4),
            const Icon(
              FeatherIcons.chevronRight,
              size: 16,
              color: KharchaColors.textMuted,
            ),
          ],
        ),
      ),
    );
  }

  Widget _navRow(
    IconData icon,
    String label,
    VoidCallback onTap, {
    bool danger = false,
  }) {
    return InkWell(
      onTap: onTap,
      child: _RowShell(
        icon: icon,
        label: label,
        labelColor: danger ? KharchaColors.danger : null,
        iconColor: danger ? KharchaColors.danger : null,
        trailing: Icon(
          FeatherIcons.chevronRight,
          size: 16,
          color: danger ? KharchaColors.danger : KharchaColors.textMuted,
        ),
      ),
    );
  }
}

class _RowShell extends StatelessWidget {
  final IconData icon;
  final String label;
  final Widget trailing;
  final Color? labelColor;
  final Color? iconColor;

  const _RowShell({
    required this.icon,
    required this.label,
    required this.trailing,
    this.labelColor,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        children: [
          Icon(icon, size: 18, color: iconColor ?? KharchaColors.textSecondary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: KharchaTypography.body.copyWith(
                color: labelColor ?? KharchaColors.textPrimary,
              ),
            ),
          ),
          trailing,
        ],
      ),
    );
  }
}

class _StaticRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _StaticRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return _RowShell(
      icon: icon,
      label: label,
      trailing: Text(value, style: KharchaTypography.caption),
    );
  }
}
