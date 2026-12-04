import '../domain/reminder_plan.dart';

/// Port over the platform notification plugin, so reminder logic is
/// testable without a device.
abstract interface class NotificationGateway {
  Future<void> initialize({void Function(String? payload)? onTap});

  /// Requests POST_NOTIFICATIONS (Android 13+). Returns whether granted.
  Future<bool> requestPermission();

  Future<bool> areEnabled();

  Future<Set<int>> pendingIds();

  /// Schedules (or replaces) a reminder at its local date and hour.
  /// Throws if the platform refuses (e.g. notifications blocked).
  Future<void> schedule(PlannedReminder r);

  Future<void> cancel(int id);

  Future<void> cancelAll();

  /// Payload of the notification that launched the app, if any.
  Future<String?> launchPayload();
}
