import 'dart:ui' show Color;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../core/utils/logger.dart';
import '../domain/reminder_plan.dart';
import 'notification_gateway.dart';

/// The instant a reminder fires: its calendar day and wall-clock hour in
/// the phone's current time zone. Stored as wall-clock values, so a reminder
/// stays at 09:00 local across daylight-saving changes and travel (the plan
/// is re-resolved when the time zone changes).
tz.TZDateTime reminderInstant(PlannedReminder r, [tz.Location? location]) =>
    tz.TZDateTime(
      location ?? tz.local,
      r.date.year,
      r.date.month,
      r.date.day,
      r.hour,
    );

/// flutter_local_notifications implementation. Uses inexact alarms: Android
/// may deliver reminders some minutes late to save battery, which is fine
/// for day-ahead reminders and avoids the exact-alarm permission.
class FlnNotificationGateway implements NotificationGateway {
  FlnNotificationGateway([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _ready = false;

  static const _channel = AndroidNotificationDetails(
    'onevault_reminders',
    'Renewal reminders',
    channelDescription: 'Upcoming renewals and free trials ending',
    importance: Importance.defaultImportance,
    priority: Priority.defaultPriority,
    color: _red,
    icon: 'ic_stat_onevault',
  );
  static const _red = Color(0xFFD71920);

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Future<void> initialize({void Function(String? payload)? onTap}) async {
    if (_ready) return;
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_onevault'),
      ),
      onDidReceiveNotificationResponse: (r) => onTap?.call(r.payload),
    );
    _ready = true;
  }

  @override
  Future<bool> requestPermission() async =>
      await _android?.requestNotificationsPermission() ?? false;

  @override
  Future<bool> areEnabled() async =>
      await _android?.areNotificationsEnabled() ?? false;

  @override
  Future<Set<int>> pendingIds() async =>
      (await _plugin.pendingNotificationRequests()).map((p) => p.id).toSet();

  @override
  Future<void> schedule(PlannedReminder r) async {
    final when = reminderInstant(r);
    if (!when.isAfter(tz.TZDateTime.now(tz.local))) return;
    try {
      await _plugin.zonedSchedule(
        id: r.id,
        title: r.title,
        body: r.body,
        scheduledDate: when,
        notificationDetails: const NotificationDetails(android: _channel),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: r.subscriptionId,
      );
    } catch (e, st) {
      AppLog.error('reminders', 'schedule failed', e, st);
      // Surface the failure so the user can be told (see ReminderSync).
      rethrow;
    }
  }

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);

  @override
  Future<void> cancelAll() => _plugin.cancelAll();

  @override
  Future<String?> launchPayload() async {
    final d = await _plugin.getNotificationAppLaunchDetails();
    return d?.didNotificationLaunchApp == true
        ? d!.notificationResponse?.payload
        : null;
  }
}
