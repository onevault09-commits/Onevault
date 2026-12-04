import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../../core/utils/logger.dart';
import '../../../shared/providers.dart';
import '../../authentication/application/auth_providers.dart';
import '../../subscriptions/application/ledger_providers.dart';
import '../../subscriptions/domain/subscription.dart';
import '../data/fln_notification_gateway.dart';
import '../data/notification_gateway.dart';
import '../domain/reminder_plan.dart';

final notificationGatewayProvider = Provider<NotificationGateway>(
  (ref) => FlnNotificationGateway(),
);

/// Resolves the device time zone into `tz.local`. Returns true if it
/// changed since the last call (e.g. the user travelled).
Future<bool> refreshLocalTimeZone() async {
  try {
    tzdata.initializeTimeZones();
    final id = (await FlutterTimezone.getLocalTimezone()).identifier;
    if (tz.local.name == id) return false;
    tz.setLocalLocation(tz.getLocation(id));
    return true;
  } catch (e) {
    AppLog.warn('reminders', 'time zone lookup failed; using UTC', e);
    return false;
  }
}

/// Outcome of a sync, for tests and diagnostics.
class SyncReport {
  const SyncReport({
    required this.scheduled,
    required this.cancelled,
    required this.skipped,
    this.failed = 0,
  });
  final int scheduled;
  final int cancelled;
  final bool skipped;

  /// Reminders the platform refused to schedule.
  final int failed;
}

/// Latest scheduling problem, shown on the Notifications screen (null when
/// the last sync succeeded).
class ReminderHealth extends Notifier<String?> {
  @override
  String? build() => null;
  void set(String? message) => state = message;
}

final reminderHealthProvider = NotifierProvider<ReminderHealth, String?>(
  ReminderHealth.new,
);

/// Reconciles the OS's pending notifications with the reminder plan.
/// The ledger is the source of truth; the OS set is a disposable cache.
/// Idempotent: same plan -> no changes; ids are deterministic, so
/// rescheduling replaces instead of duplicating.
class ReminderSync {
  ReminderSync(this._ref);

  final Ref _ref;
  Future<SyncReport>? _running;
  bool _again = false;

  /// The first sync of each app launch re-registers the whole plan. The
  /// plugin's saved pending list can outlive the real OS alarms (Android
  /// drops an app's alarms on force-stop, and battery managers can do the
  /// same), so a matching list alone does not prove the alarms exist.
  /// Ids are deterministic, so this replaces and never duplicates.
  bool _verifiedThisLaunch = false;

  NotificationGateway get _gateway => _ref.read(notificationGatewayProvider);

  static const _sigKey = 'remindersSignature';

  Future<SyncReport> sync({bool force = false}) {
    if (_running != null) {
      _again = true;
      return _running!;
    }
    final run = _sync(force: force).whenComplete(() async {
      _running = null;
      if (_again) {
        _again = false;
        await sync();
      }
    });
    _running = run;
    return run;
  }

  List<PlannedReminder> currentPlan() {
    final profile = _ref.read(profileProvider).value;
    if (profile == null || !profile.notificationsEnabled) return const [];
    final subs =
        _ref.read(subscriptionsProvider).value ?? const <Subscription>[];
    return planReminders(
      subs,
      leadDays: profile.reminderLeadDays,
      now: _ref.read(clockProvider)(),
    );
  }

  Future<SyncReport> _sync({required bool force}) async {
    final local = _ref.read(localSettingsProvider);
    try {
      await _gateway.initialize();
      final plan = currentPlan();
      final signature = stableId(plan.map((r) => r.signature).join('\n'))
          .toString();
      final pending = await _gateway.pendingIds();
      final planned = {for (final r in plan) r.id};
      if (!force &&
          _verifiedThisLaunch &&
          local.getString(_sigKey) == signature &&
          pending.containsAll(planned) &&
          planned.containsAll(pending)) {
        return const SyncReport(scheduled: 0, cancelled: 0, skipped: true);
      }
      var cancelled = 0;
      for (final id in pending.difference(planned)) {
        await _gateway.cancel(id);
        cancelled++;
      }
      var failed = 0;
      for (final r in plan) {
        try {
          await _gateway.schedule(r);
        } catch (_) {
          failed++; // keep scheduling the others
        }
      }
      if (failed == 0) {
        // Only a complete sync may be skipped next time; failures retry.
        await local.setString(_sigKey, signature);
        _verifiedThisLaunch = true;
        _ref.read(reminderHealthProvider.notifier).set(null);
      } else {
        await local.remove(_sigKey);
        _ref
            .read(reminderHealthProvider.notifier)
            .set(
              failed == plan.length
                  ? 'Reminders could not be scheduled on this phone. Check that '
                        'notifications are allowed for OneVault, then reopen the app.'
                  : '$failed of ${plan.length} reminders could not be scheduled. '
                        'OneVault will retry the next time it opens.',
            );
      }
      return SyncReport(
        scheduled: plan.length - failed,
        cancelled: cancelled,
        skipped: false,
        failed: failed,
      );
    } catch (e, st) {
      AppLog.error('reminders', 'sync failed', e, st);
      _ref
          .read(reminderHealthProvider.notifier)
          .set(
            'Reminders could not be updated on this phone. OneVault will retry.',
          );
      return const SyncReport(scheduled: 0, cancelled: 0, skipped: true);
    }
  }

  Future<bool> requestPermission() async {
    await _gateway.initialize();
    final granted = await _gateway.requestPermission();
    _ref.invalidate(notificationPermissionProvider);
    if (granted) await sync(force: true);
    return granted;
  }

  Future<void> clearAll() async {
    try {
      await _gateway.initialize();
      await _gateway.cancelAll();
      await _ref.read(localSettingsProvider).remove(_sigKey);
    } catch (e) {
      AppLog.warn('reminders', 'cancelAll failed', e);
    }
  }
}

final reminderSyncProvider = Provider<ReminderSync>(ReminderSync.new);

/// Notification permission state for the Settings screen.
final notificationPermissionProvider = FutureProvider<bool>(
  (ref) => ref.watch(notificationGatewayProvider).areEnabled(),
);

/// Keeps reminders in step with the ledger and preferences. Watched once
/// from the app root.
final reminderCoordinatorProvider = Provider<void>((ref) {
  Timer? debounce;
  void schedule() {
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 600), () {
      ref.read(reminderSyncProvider).sync();
    });
  }

  ref.onDispose(() => debounce?.cancel());
  ref.listen(subscriptionsProvider, (_, next) {
    if (next.hasValue) schedule();
  });
  ref.listen(
    profileProvider.select(
      (p) => (p.value?.reminderLeadDays, p.value?.notificationsEnabled),
    ),
    (_, _) => schedule(),
  );
  ref.listen(sessionKeyProvider, (prev, next) {
    if (prev?.value != null && next.value == null) {
      ref.read(reminderSyncProvider).clearAll();
    }
  });
});
