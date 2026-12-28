import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import '../../features/geofence/data/quick_log_handler.dart';

const endOfDaySummaryKey = 'kharcha_end_of_day_summary';
const weeklyDigestKey = 'kharcha_weekly_digest';
const _endOfDayNotificationId = 9001;
const _weeklyDigestNotificationId = 9002;
const _budgetAlertNotificationId = 9003;
const _spendPromptChannelId = 'geofence_exit_channel';
const _spendPromptChannel = AndroidNotificationChannel(
  _spendPromptChannelId,
  'Spending Prompts',
  description: 'Notifications asking how much you spent after leaving a place',
  importance: Importance.high,
);

class NotificationService {
  NotificationService._();

  static final instance = NotificationService._();

  final _plugin = FlutterLocalNotificationsPlugin();
  void Function(String payload)? _onTapped;
  Future<void>? _initialization;
  bool _tzInitialized = false;
  bool _enabled = true;

  /// Runs the real platform initialize() exactly once. Safe to call from
  /// multiple places (GeofenceManager on permission grant, Budget Setup
  /// screen when scheduling toggles). Concurrent callers wait for the same
  /// platform setup, and a failed setup can be retried.
  Future<void> ensureInitialized({
    void Function(String payload)? onNotificationTapped,
  }) async {
    if (onNotificationTapped != null) _onTapped = onNotificationTapped;
    final pending = _initialization;
    if (pending != null) {
      await pending;
      return;
    }

    final initialization = _initialize();
    _initialization = initialization;
    try {
      await initialization;
    } catch (_) {
      if (identical(_initialization, initialization)) _initialization = null;
      rethrow;
    }
  }

  Future<void> _initialize() async {
    final prefs = await SharedPreferences.getInstance();
    _enabled = prefs.getBool('kharcha_notifications') ?? true;
    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const settings = InitializationSettings(android: androidSettings);

    await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        if (payload == null) return;

        // The "Log amount" inline reply never opens app UI - handle it the
        // same way whether the app happens to be alive (this path) or was
        // fully killed (notificationBackgroundResponseHandler below).
        if (response.actionId == quickLogActionId && response.input != null) {
          handleQuickLogResponse(payload, response.input!);
          return;
        }

        _onTapped?.call(payload);
      },
      onDidReceiveBackgroundNotificationResponse:
          notificationBackgroundResponseHandler,
    );

    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await androidPlugin?.createNotificationChannel(_spendPromptChannel);

    // Android 13+ requires this separate runtime permission; older versions
    // grant it automatically. Callers check the effective state afterward.
    await androidPlugin?.requestNotificationsPermission();
  }

  Future<bool> get notificationsEnabled async {
    await ensureInitialized();
    final enabled = await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.areNotificationsEnabled();
    // No Android implementation means this is running on a platform where
    // this Android-specific gate does not apply.
    return enabled ?? true;
  }

  /// Back-compat alias used by GeofenceManager.
  Future<void> init({void Function(String payload)? onNotificationTapped}) {
    return ensureInitialized(onNotificationTapped: onNotificationTapped);
  }

  /// Profile's master switch: spend prompts, budget alerts and reminders.
  Future<void> setNotificationsEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('kharcha_notifications', enabled);
    _enabled = enabled;
    await _applyReminders();
  }

  /// Returns the payload of a notification whose tap *launched* the app,
  /// or null if it started normally.
  ///
  /// This is not redundant with [ensureInitialized]'s tap callback:
  /// flutter_local_notifications deliberately does not invoke
  /// `onDidReceiveNotificationResponse` when the tap is what started a
  /// dead process - that launch is only ever reported here. Without this,
  /// tapping a spend prompt that had been sitting in the shade since
  /// before Android reclaimed the app would just open the Dashboard and
  /// silently drop the prompt.
  ///
  /// Safe to call before or after [ensureInitialized]; returns null rather
  /// than throwing if the platform has nothing to report.
  Future<String?> consumeLaunchPayload() async {
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      if (details == null || !details.didNotificationLaunchApp) return null;

      final response = details.notificationResponse;
      if (response == null) return null;

      // An inline "Log amount" reply that cold-started the app should
      // still save straight away, exactly as it would have if the app had
      // been alive - it never opens UI either way.
      if (response.actionId == quickLogActionId && response.input != null) {
        final payload = response.payload;
        if (payload != null) {
          await handleQuickLogResponse(payload, response.input!);
        }
        return null;
      }

      return response.payload;
    } catch (_) {
      // No platform implementation (tests) - nothing was launched by a tap.
      return null;
    }
  }

  Future<void> showSpendPrompt({
    required int id,
    required String title,
    required String body,
    required String payload,
  }) async {
    await ensureInitialized();
    if (!_enabled) {
      debugPrint(
        'Spend prompt notification was not shown: app setting is disabled.',
      );
      return;
    }
    if (!await notificationsEnabled) {
      debugPrint(
        'Spend prompt notification was not shown: Android notifications are disabled.',
      );
      return;
    }

    const androidDetails = AndroidNotificationDetails(
      _spendPromptChannelId,
      'Spending Prompts',
      channelDescription:
          'Notifications asking how much you spent after leaving a place',
      importance: Importance.high,
      priority: Priority.high,
      // Lets the amount be typed and saved right from the notification
      // shade - inside or outside the app - instead of always requiring a
      // full tap into the Spend Prompt sheet.
      actions: [
        AndroidNotificationAction(
          quickLogActionId,
          'Log amount',
          inputs: [AndroidNotificationActionInput(label: quickLogInputLabel)],
        ),
      ],
    );
    const details = NotificationDetails(android: androidDetails);

    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: details,
      payload: payload,
    );
  }

  /// Immediate (not scheduled) alert fired when a newly logged expense
  /// pushes this month's spend across the user's alert threshold, or past
  /// the budget entirely. Reuses one fixed id so a later alert replaces an
  /// earlier one in the shade rather than stacking duplicates.
  Future<void> showBudgetAlert({
    required String title,
    required String body,
  }) async {
    await ensureInitialized();
    if (!_enabled) return;
    const androidDetails = AndroidNotificationDetails(
      'budget_alert_channel',
      'Budget Alerts',
      channelDescription:
          'Alerts when your spending crosses your budget threshold',
      importance: Importance.high,
      priority: Priority.high,
    );

    await _plugin.show(
      id: _budgetAlertNotificationId,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(android: androidDetails),
    );
  }

  void _ensureTimezone() {
    if (_tzInitialized) return;
    tz_data.initializeTimeZones();
    // No device-timezone-detection package wired up; Kathmandu is a
    // reasonable fixed default for this Nepal-focused app.
    tz.setLocalLocation(tz.getLocation('Asia/Kathmandu'));
    _tzInitialized = true;
  }

  tz.TZDateTime _nextInstanceOfTime(int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    if (scheduled.isBefore(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  tz.TZDateTime _nextInstanceOfSunday(int hour, int minute) {
    var scheduled = _nextInstanceOfTime(hour, minute);
    while (scheduled.weekday != DateTime.sunday) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  /// Schedules (or cancels) a daily 8 PM "today's summary" notification.
  Future<void> setEndOfDaySummaryEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(endOfDaySummaryKey, enabled);
    await _scheduleEndOfDaySummary(enabled);
  }

  /// Re-applies the saved reminder choices after the master switch changes.
  Future<void> _applyReminders() async {
    final prefs = await SharedPreferences.getInstance();
    await _scheduleEndOfDaySummary(prefs.getBool(endOfDaySummaryKey) ?? false);
    await _scheduleWeeklyDigest(prefs.getBool(weeklyDigestKey) ?? false);
  }

  Future<void> _scheduleEndOfDaySummary(bool wanted) async {
    await ensureInitialized();
    await _plugin.cancel(id: _endOfDayNotificationId);
    if (!wanted || !_enabled) return;

    _ensureTimezone();
    const androidDetails = AndroidNotificationDetails(
      'daily_summary_channel',
      'Daily Summary',
      channelDescription: "Your end-of-day spending summary",
      importance: Importance.defaultImportance,
    );

    await _plugin.zonedSchedule(
      id: _endOfDayNotificationId,
      title: "Today's summary is ready",
      body: 'See what you spent today in Kharcha.',
      scheduledDate: _nextInstanceOfTime(20, 0),
      notificationDetails: const NotificationDetails(android: androidDetails),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  /// Schedules (or cancels) a weekly Sunday 9 AM digest notification.
  Future<void> setWeeklyDigestEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(weeklyDigestKey, enabled);
    await _scheduleWeeklyDigest(enabled);
  }

  Future<void> _scheduleWeeklyDigest(bool wanted) async {
    await ensureInitialized();
    await _plugin.cancel(id: _weeklyDigestNotificationId);
    if (!wanted || !_enabled) return;

    _ensureTimezone();
    const androidDetails = AndroidNotificationDetails(
      'weekly_digest_channel',
      'Weekly Digest',
      channelDescription: 'Your weekly spending digest',
      importance: Importance.defaultImportance,
    );

    await _plugin.zonedSchedule(
      id: _weeklyDigestNotificationId,
      title: 'Your weekly digest',
      body: 'See how this week compared to last week in Kharcha.',
      scheduledDate: _nextInstanceOfSunday(9, 0),
      notificationDetails: const NotificationDetails(android: androidDetails),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
    );
  }
}
