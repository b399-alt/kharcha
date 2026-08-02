import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../core/services/auth_service.dart';
import '../../../../core/services/currency_service.dart';
import '../../../../core/services/transaction_store.dart';
import '../../../../shared/utils/date_format.dart';
import '../../../../shared/utils/format.dart';
import '../../../../shared/utils/transaction_stats.dart';
import '../../../auth_onboarding/presentation/pages/splash_screen.dart';
import '../../../budget/presentation/pages/budget_setup_screen.dart';
import '../../../geofence/data/geofence_manager.dart';
import '../../../reports/presentation/pages/export_screen.dart';
import 'edit_profile_screen.dart';

const _minTimeOptions = ['2 min', '5 min', '10 min'];
const _alertThresholdPercents = [70, 80, 90];
const _defaultTypeOptions = ['Personal', 'Work', 'Official', 'Business'];

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _locationTracking = true;
  bool _notifications = true;
  bool _wifiOnlySync = false;
  bool _showTypeToggleOnPrompt = true;
  int _minTimeIndex = 1;
  int _defaultTypeIndex = 0;
  bool _isSavingAlertThreshold = false;

  void _cycle(int current, int length, ValueChanged<int> onChanged) {
    onChanged((current + 1) % length);
  }

  Future<void> _cycleAlertThreshold() async {
    final current = AuthController.instance.currentUser?.alertThresholdPercent ?? 80;
    final currentIndex = _alertThresholdPercents.indexOf(current);
    final next = _alertThresholdPercents[
        ((currentIndex < 0 ? 0 : currentIndex) + 1) % _alertThresholdPercents.length];

    setState(() => _isSavingAlertThreshold = true);
    try {
      await AuthController.instance.updateAlertThreshold(next);
    } on AuthException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _isSavingAlertThreshold = false);
    }
  }

  void _showComingSoon(String feature) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$feature is coming soon.')),
    );
  }

  void _showDataInfo() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: KharchaColors.surfaceElevated,
        title: const Text('Your data', style: KharchaTypography.title),
        content: Text(
          'Expenses are stored on your account, so they follow you if you '
          'sign in on another device. Your location is never shared with '
          'third parties beyond the OpenStreetMap lookup needed to name a '
          'place.',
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
          'This permanently deletes every expense saved on your account. '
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

    try {
      await TransactionStore.instance.deleteAll();
    } on TransactionException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('All saved expenses were deleted.')),
    );
  }

  Future<void> _confirmLogOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: KharchaColors.surfaceElevated,
        title: const Text('Log out?', style: KharchaTypography.title),
        content: Text(
          'Location tracking will stop. Your saved expenses stay on this '
          'device and will be here when you sign back in.',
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

    await AuthController.instance.logOut();
    TransactionStore.instance.clear();

    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const SplashScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KharchaColors.background,
      body: SafeArea(
        child: ListView(
          key: const Key('profileScrollView'),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            _buildHeader(),
            const SizedBox(height: 24),
            _buildStreakSection(),
            const SizedBox(height: 24),
            _buildSection('TRACKING', [
              _toggleRow(
                FeatherIcons.mapPin,
                'Location tracking',
                _locationTracking,
                (v) => setState(() => _locationTracking = v),
              ),
              _toggleRow(
                FeatherIcons.bell,
                'Notifications',
                _notifications,
                (v) => setState(() => _notifications = v),
              ),
              _valueRow(
                FeatherIcons.clock,
                'Minimum time before prompt',
                _minTimeOptions[_minTimeIndex],
                () => setState(() => _cycle(
                      _minTimeIndex,
                      _minTimeOptions.length,
                      (v) => _minTimeIndex = v,
                    )),
              ),
              _toggleRow(
                FeatherIcons.wifiOff,
                'Sync only on Wi-Fi',
                _wifiOnlySync,
                (v) => setState(() => _wifiOnlySync = v),
              ),
            ]),
            _buildSection('BUDGET', [
              _valueRow(
                FeatherIcons.dollarSign,
                'Monthly budget',
                (AuthController.instance.currentUser?.monthlyBudget ?? 0) == 0
                    ? 'Not set'
                    : formatRs(AuthController.instance.currentUser!.monthlyBudget),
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
                () => setState(() => _cycle(
                      _defaultTypeIndex,
                      _defaultTypeOptions.length,
                      (v) => _defaultTypeIndex = v,
                    )),
              ),
              _toggleRow(
                FeatherIcons.toggleRight,
                'Show type toggle on prompt',
                _showTypeToggleOnPrompt,
                (v) => setState(() => _showTypeToggleOnPrompt = v),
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
                        final next = codes[(codes.indexOf(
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
                'Export Your Expences',
                () => showExportScreen(context),
              ),
              _navRow(
                FeatherIcons.share2,
                'Share business expenses',
                () => showExportScreen(context),
              ),
            ]),
            _buildSection('PRIVACY', [
              _navRow(FeatherIcons.info, 'What data we store', _showDataInfo),
              _navRow(
                FeatherIcons.trash2,
                'Delete all data',
                _confirmDeleteAllData,
                danger: true,
              ),
            ]),
            _buildSection('ABOUT', [
              const _StaticRow(
                icon: FeatherIcons.fileText,
                label: 'Version',
                value: '1.0.0',
              ),
              const _StaticRow(
                icon: FeatherIcons.map,
                label: 'Maps & location data',
                value: 'Powered by OpenStreetMap',
              ),
              _navRow(
                FeatherIcons.star,
                'Rate the app',
                () => _showComingSoon('App rating'),
              ),
            ]),
            _buildSection('ACCOUNT', [
              _navRow(
                FeatherIcons.logOut,
                'Log out',
                _confirmLogOut,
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
    final memberSince = user != null
        ? 'Member since ${kMonthNames[user.createdAt.month - 1]} ${user.createdAt.year}'
        : 'Not signed in';
    final photoBase64 = user?.photoBase64;

    final row = Row(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: const BoxDecoration(
            color: KharchaColors.primary,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: photoBase64 == null
              ? Text(
                  _initialsFor(name),
                  style: const TextStyle(
                    fontFamily: KharchaTypography.fontFamily,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                )
              : ClipOval(
                  child: Image.memory(
                    _decodePhoto(photoBase64),
                    width: 64,
                    height: 64,
                    fit: BoxFit.cover,
                  ),
                ),
        ),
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
        if (user != null)
          const Icon(
            FeatherIcons.chevronRight,
            size: 18,
            color: KharchaColors.textMuted,
          ),
      ],
    );

    if (user == null) return row;

    return InkWell(
      onTap: () async {
        await showEditProfileScreen(context);
        if (mounted) setState(() {});
      },
      borderRadius: BorderRadius.circular(16),
      child: row,
    );
  }

  String _initialsFor(String name) {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1)).toUpperCase();
  }

  Uint8List _decodePhoto(String dataUri) {
    final commaIndex = dataUri.indexOf(',');
    final base64Part = commaIndex == -1 ? dataUri : dataUri.substring(commaIndex + 1);
    return base64Decode(base64Part);
  }

  Widget _buildStreakSection() {
    return ListenableBuilder(
      listenable: TransactionStore.instance,
      builder: (context, _) {
        final all = TransactionStore.instance.transactions;
        final budget = AuthController.instance.currentUser?.monthlyBudget ?? 0;
        final badges = computeBadges(all, monthlyBudget: budget);

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: KharchaColors.surface,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Badges', style: KharchaTypography.title),
              const SizedBox(height: 16),
              SizedBox(
                height: 72,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: badges.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    final badge = badges[index];
                    final color = badge.earned
                        ? KharchaColors.primary
                        : KharchaColors.textMuted;
                    return Column(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: badge.earned
                                ? KharchaColors.primary.withValues(alpha: 0.15)
                                : KharchaColors.background,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(badge.icon, size: 20, color: color),
                        ),
                        const SizedBox(height: 6),
                        SizedBox(
                          width: 64,
                          child: Text(
                            badge.label,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: KharchaTypography.tagLabel.copyWith(color: color),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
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
          Container(
            decoration: BoxDecoration(
              color: KharchaColors.surface,
              borderRadius: BorderRadius.circular(16),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(children: rows),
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
      padding: const EdgeInsets.symmetric(vertical: 14),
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

  const _StaticRow({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return _RowShell(
      icon: icon,
      label: label,
      trailing: Text(value, style: KharchaTypography.caption),
    );
  }
}
