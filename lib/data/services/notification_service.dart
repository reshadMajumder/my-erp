import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../core/utils/db_parsers.dart';
import '../../domain/models/infra_asset.dart';
import '../../domain/models/payment.dart';
import '../../domain/models/project.dart';
import '../../domain/models/reminder.dart';
import '../../domain/models/sprint.dart';
import '../../domain/use_cases/notification_schedule_planner.dart';

abstract class AppNotificationService {
  bool get isSupported;
  bool get isEnabled;
  int get scheduledCount;

  Future<void> initialize();
  Future<void> setEnabled(bool enabled);

  Future<void> syncAlertsAndSchedules({
    required List<AlertItem> alerts,
    required List<Project> projects,
    required List<Sprint> sprints,
    required List<ClientPayment> payments,
    required List<InfraAsset> infraAssets,
  });

  Future<bool> sendTestNotification();
}

class NoOpNotificationService implements AppNotificationService {
  @override
  bool get isSupported => false;

  @override
  bool get isEnabled => false;

  @override
  int get scheduledCount => 0;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> setEnabled(bool enabled) async {}

  @override
  Future<void> syncAlertsAndSchedules({
    required List<AlertItem> alerts,
    required List<Project> projects,
    required List<Sprint> sprints,
    required List<ClientPayment> payments,
    required List<InfraAsset> infraAssets,
  }) async {}

  @override
  Future<bool> sendTestNotification() async => false;
}

class LocalNotificationService implements AppNotificationService {
  LocalNotificationService({
    NotificationSchedulePlanner? planner,
  }) : _planner = planner ?? const NotificationSchedulePlanner();

  static const String _enabledPrefsKey = 'erp_notifications_enabled';
  static const String _shownTodayPrefsKey = 'erp_notified_keys_today';
  static const String _shownDatePrefsKey = 'erp_notified_date';

  static const AndroidNotificationDetails _androidDetails =
      AndroidNotificationDetails(
    'erp_reminders_channel',
    'Agency ERP Reminders',
    channelDescription:
        'Sprint deadlines, payment reminders, commissions & domain renewals',
    importance: Importance.high,
    priority: Priority.high,
  );

  static const DarwinNotificationDetails _darwinDetails =
      DarwinNotificationDetails(
    presentAlert: true,
    presentBadge: true,
    presentSound: true,
  );

  static const NotificationDetails _details = NotificationDetails(
    android: _androidDetails,
    iOS: _darwinDetails,
    macOS: _darwinDetails,
  );

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final NotificationSchedulePlanner _planner;

  bool _initialized = false;
  bool _enabled = true;
  int _scheduledCount = 0;

  @override
  bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS);

  @override
  bool get isEnabled => _enabled;

  @override
  int get scheduledCount => _scheduledCount;

  @override
  Future<void> initialize() async {
    if (!isSupported || _initialized) return;
    try {
      tz_data.initializeTimeZones();
      final prefs = await SharedPreferences.getInstance();
      _enabled = prefs.getBool(_enabledPrefsKey) ?? true;

      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: true,
          requestBadgePermission: true,
          requestSoundPermission: true,
        ),
        macOS: DarwinInitializationSettings(
          requestAlertPermission: true,
          requestBadgePermission: true,
          requestSoundPermission: true,
        ),
      );

      await _plugin.initialize(settings: settings);

      if (defaultTargetPlatform == TargetPlatform.android) {
        await _plugin
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>()
            ?.requestNotificationsPermission();
      }
      _initialized = true;
    } catch (e) {
      debugPrint('Notification init skipped: $e');
    }
  }

  @override
  Future<void> setEnabled(bool enabled) async {
    _enabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledPrefsKey, enabled);
    if (!enabled && _initialized) {
      try {
        await _plugin.cancelAll();
        _scheduledCount = 0;
      } catch (_) {}
    }
  }

  @override
  Future<void> syncAlertsAndSchedules({
    required List<AlertItem> alerts,
    required List<Project> projects,
    required List<Sprint> sprints,
    required List<ClientPayment> payments,
    required List<InfraAsset> infraAssets,
  }) async {
    if (!isSupported || !_initialized || !_enabled) return;

    try {
      final now = DateTime.now();
      final specs = _planner.buildSchedule(
        now: now,
        projects: projects,
        sprints: sprints,
        payments: payments,
        infraAssets: infraAssets,
      );

      // Clear stale schedules and register upcoming 9:00 AM reminders.
      await _plugin.cancelAll();
      var scheduled = 0;
      for (final spec in specs) {
        final tzDate = tz.TZDateTime.from(spec.scheduledAt, tz.local);
        if (!tzDate.isAfter(tz.TZDateTime.now(tz.local))) continue;
        await _plugin.zonedSchedule(
          id: spec.id,
          title: spec.title,
          body: spec.body,
          scheduledDate: tzDate,
          notificationDetails: _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: spec.payloadRoute,
        );
        scheduled++;
      }
      _scheduledCount = scheduled;

      // Show immediate banner for newly urgent/critical alerts (max once/day per key).
      await _showDailyUrgentAlerts(alerts, now);
    } catch (e) {
      debugPrint('Notification sync error: $e');
    }
  }

  Future<void> _showDailyUrgentAlerts(
    List<AlertItem> alerts,
    DateTime now,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final todayKey = formatSqlDate(now);
    final lastDate = prefs.getString(_shownDatePrefsKey);
    final alreadyShown = lastDate == todayKey
        ? (prefs.getStringList(_shownTodayPrefsKey)?.toSet() ?? <String>{})
        : <String>{};

    final urgent = alerts
        .where((a) =>
            a.severity == AlertSeverity.critical ||
            a.severity == AlertSeverity.urgent)
        .take(3)
        .toList();

    var changed = false;
    for (final alert in urgent) {
      if (alreadyShown.contains(alert.reminderKey)) continue;
      await _plugin.show(
        id: NotificationSchedulePlanner.stableId('live:${alert.reminderKey}'),
        title: '${alert.severity.label}: ${alert.category.label}',
        body: alert.title,
        notificationDetails: _details,
        payload: alert.targetRoute,
      );
      alreadyShown.add(alert.reminderKey);
      changed = true;
    }

    if (changed || lastDate != todayKey) {
      await prefs.setString(_shownDatePrefsKey, todayKey);
      await prefs.setStringList(_shownTodayPrefsKey, alreadyShown.toList());
    }
  }

  @override
  Future<bool> sendTestNotification() async {
    if (!isSupported) return false;
    if (!_initialized) await initialize();
    if (!_initialized) return false;
    try {
      await _plugin.show(
        id: 999001,
        title: 'Agency ERP — Test Notification',
        body: 'Notifications are working! Sprint, payment & domain reminders are active.',
        notificationDetails: _details,
      );
      return true;
    } catch (e) {
      debugPrint('Test notification failed: $e');
      return false;
    }
  }
}
