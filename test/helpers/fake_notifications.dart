import 'package:onevault/features/reminders/data/notification_gateway.dart';
import 'package:onevault/features/reminders/domain/reminder_plan.dart';

/// In-memory notification gateway that behaves like the OS pending set.
class FakeNotificationGateway implements NotificationGateway {
  final Map<int, PlannedReminder> pending = {};
  bool granted = true;
  bool grantOnRequest = true;
  int scheduleCalls = 0;
  int cancelCalls = 0;
  String? launch;

  @override
  Future<void> initialize({void Function(String? payload)? onTap}) async {}

  @override
  Future<bool> requestPermission() async {
    granted = grantOnRequest;
    return granted;
  }

  @override
  Future<bool> areEnabled() async => granted;

  @override
  Future<Set<int>> pendingIds() async => pending.keys.toSet();

  /// When true, scheduling throws like a platform refusal.
  bool failSchedule = false;

  @override
  Future<void> schedule(PlannedReminder r) async {
    scheduleCalls++;
    if (failSchedule) throw StateError('platform refused');
    pending[r.id] = r; // same id replaces, like the OS
  }

  @override
  Future<void> cancel(int id) async {
    cancelCalls++;
    pending.remove(id);
  }

  @override
  Future<void> cancelAll() async => pending.clear();

  @override
  Future<String?> launchPayload() async => launch;

  /// Simulates a reboot where the OS dropped all alarms.
  void simulateRebootLoss() => pending.clear();
}
