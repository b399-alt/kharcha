import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:notification_listener_service/notification_event.dart';
import 'package:notification_listener_service/notification_listener_service.dart';

import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../data/payment_alert_parser.dart';

/// Test-only screen, reachable from Profile in debug builds. It shows what
/// the parser makes of each eSewa or Khalti notification. Nothing is saved
/// as an expense and nothing leaves the phone. Other apps' notifications are
/// dropped before they reach this screen's state.
class PaymentAlertTestScreen extends StatefulWidget {
  const PaymentAlertTestScreen({super.key});

  @override
  State<PaymentAlertTestScreen> createState() => _PaymentAlertTestScreenState();
}

class _SeenAlert {
  _SeenAlert(this.event, this.result);

  final ServiceNotificationEvent event;
  final AlertParseResult result;
}

class _PaymentAlertTestScreenState extends State<PaymentAlertTestScreen> {
  bool? _granted;
  StreamSubscription<ServiceNotificationEvent>? _subscription;
  final List<_SeenAlert> _seen = [];
  final Set<String> _keys = {};

  @override
  void initState() {
    super.initState();
    unawaited(_checkAccess());
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _checkAccess() async {
    if (!Platform.isAndroid) {
      setState(() => _granted = false);
      return;
    }
    final granted = await NotificationListenerService.isPermissionGranted();
    if (!mounted) return;
    setState(() => _granted = granted);
    if (granted) _listen();
  }

  void _listen() {
    _subscription ??= NotificationListenerService.notificationsStream.listen(
      _handle,
      onError: (Object error) =>
          debugPrint('Notification stream failed: ${error.runtimeType}'),
    );
  }

  void _handle(ServiceNotificationEvent event) {
    if (event.hasRemoved) return;
    if (paymentSourceFor(event.packageName) == null) return;
    final result = parsePaymentAlert(
      packageName: event.packageName,
      title: event.title,
      text: event.content,
      postedAt: event.timestamp > 0
          ? DateTime.fromMillisecondsSinceEpoch(event.timestamp)
          : DateTime.now(),
      notificationKey: '${event.id}-${event.timestamp}',
    );
    final key = result.alert?.dedupeKey ??
        '${event.packageName}|${event.id}|${event.timestamp}|${event.content}';
    if (!_keys.add(key)) return;
    if (!mounted) return;
    setState(() => _seen.insert(0, _SeenAlert(event, result)));
  }

  Future<void> _readTray() async {
    final active = await NotificationListenerService.getActiveNotifications();
    for (final event in active) {
      _handle(event);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Checked ${active.length} notifications in the tray.')),
    );
  }

  Future<void> _askForAccess() async {
    final agreed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: KharchaColors.surfaceElevated,
        title: const Text('Read payment alerts?', style: KharchaTypography.title),
        content: Text(
          'Kharcha will read notifications from eSewa and Khalti to find the '
          'amount and who you paid. It ignores every other app. On this test '
          'screen nothing is saved and nothing leaves your phone.\n\n'
          'Android will open its notification access page next. Turn Kharcha '
          'on there, then come back.',
          style: KharchaTypography.body.copyWith(
            color: KharchaColors.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Agree and continue'),
          ),
        ],
      ),
    );
    if (agreed != true) return;
    await NotificationListenerService.requestPermission();
    await _checkAccess();
  }

  Future<void> _copyTexts() async {
    final buffer = StringBuffer();
    for (final seen in _seen.reversed) {
      buffer
        ..writeln('[${seen.event.packageName}] ${seen.event.title}')
        ..writeln(seen.event.content)
        ..writeln('-> ${_describe(seen.result)}')
        ..writeln();
    }
    await Clipboard.setData(ClipboardData(text: buffer.toString()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Copied. Paste it to Claude to tune the parser.')),
    );
  }

  String _describe(AlertParseResult result) {
    final alert = result.alert;
    if (alert == null) return 'Skipped: ${result.skipReason!.name}';
    final merchant = alert.merchant ?? 'no merchant found';
    return 'Would log Rs ${alert.amount.toStringAsFixed(2)} via '
        '${alert.source}, $merchant';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KharchaColors.background,
      appBar: AppBar(
        backgroundColor: KharchaColors.background,
        title: const Text('Payment alert test', style: KharchaTypography.title),
        actions: [
          if (_seen.isNotEmpty)
            IconButton(
              tooltip: 'Copy alert texts',
              onPressed: _copyTexts,
              icon: const Icon(Icons.copy),
            ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    final granted = _granted;
    if (granted == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (!granted) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Kharcha needs notification access to test reading eSewa and '
              'Khalti alerts.',
              style: KharchaTypography.body,
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: Platform.isAndroid ? _askForAccess : null,
              child: const Text('Allow access'),
            ),
          ],
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Make a small eSewa or Khalti payment, or tap below to check alerts '
          'already in your notification tray. Nothing here is saved.',
          style: KharchaTypography.body.copyWith(
            color: KharchaColors.textSecondary,
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: _readTray,
          child: const Text('Check notification tray'),
        ),
        const SizedBox(height: 20),
        if (_seen.isEmpty)
          const Text(
            'No eSewa or Khalti alerts yet.',
            style: KharchaTypography.caption,
          ),
        for (final seen in _seen)
          _AlertCard(seen: seen, summary: _describe(seen.result)),
      ],
    );
  }
}

class _AlertCard extends StatelessWidget {
  const _AlertCard({required this.seen, required this.summary});

  final _SeenAlert seen;
  final String summary;

  @override
  Widget build(BuildContext context) {
    final parsed = seen.result.isParsed;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: KharchaColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: KharchaColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            summary,
            style: KharchaTypography.body.copyWith(
              color: parsed ? KharchaColors.success : KharchaColors.warning,
            ),
          ),
          const SizedBox(height: 8),
          Text(seen.event.title, style: KharchaTypography.caption),
          Text(seen.event.content, style: KharchaTypography.caption),
        ],
      ),
    );
  }
}
