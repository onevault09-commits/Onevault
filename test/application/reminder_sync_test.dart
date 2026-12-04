import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onevault/features/authentication/application/auth_providers.dart';
import 'package:onevault/features/reminders/application/reminder_sync.dart';
import 'package:onevault/features/reminders/data/notification_gateway.dart';
import 'package:onevault/features/settings/domain/user_profile.dart';
import 'package:onevault/features/subscriptions/application/ledger_providers.dart';
import 'package:onevault/features/subscriptions/domain/subscription.dart';
import 'package:onevault/shared/providers.dart';

import '../domain/billing_test.dart' show sub;
import '../helpers/fake_notifications.dart';
import '../helpers/test_app.dart';

void main() {
  late FakeNotificationGateway gateway;
  late StreamController<List<Subscription>> subs;
  late StreamController<UserProfile?> profile;
  late ProviderContainer container;

  UserProfile prefs({int lead = 3, bool enabled = true}) => UserProfile(
    uid: 'u1',
    displayName: 'U',
    email: 'u@example.com',
    reminderLeadDays: lead,
    notificationsEnabled: enabled,
    onboardingCompleted: true,
  );

  Future<void> emit({List<Subscription>? list, UserProfile? p}) async {
    if (list != null) subs.add(list);
    if (p != null) profile.add(p);
    await Future<void>.delayed(Duration.zero);
    // Read so the stream providers observe the new values.
    container.read(subscriptionsProvider);
    container.read(profileProvider);
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }

  setUp(() async {
    gateway = FakeNotificationGateway();
    subs = StreamController.broadcast();
    profile = StreamController.broadcast();
    final local = await memoryLocalSettings();
    container = ProviderContainer(
      overrides: [
        localSettingsProvider.overrideWithValue(local),
        notificationGatewayProvider.overrideWithValue(
          gateway as NotificationGateway,
        ),
        clockProvider.overrideWithValue(() => DateTime(2026, 9, 10, 8)),
        subscriptionsProvider.overrideWith((ref) => subs.stream),
        profileProvider.overrideWith((ref) => profile.stream),
      ],
    );
    container.listen(subscriptionsProvider, (_, _) {});
    container.listen(profileProvider, (_, _) {});
  });

  tearDown(() async {
    container.dispose();
    await subs.close();
    await profile.close();
  });

  ReminderSync sync() => container.read(reminderSyncProvider);

  test('schedules the plan', () async {
    await emit(
      list: [sub(id: 'a', start: '2026-01-15')],
      p: prefs(),
    );
    final r = await sync().sync();
    expect(r.scheduled, 2);
    expect(gateway.pending, hasLength(2));
  });

  test('a repeated sync does not duplicate or reschedule', () async {
    await emit(
      list: [sub(id: 'a', start: '2026-01-15')],
      p: prefs(),
    );
    await sync().sync();
    final calls = gateway.scheduleCalls;
    final again = await sync().sync();
    expect(again.skipped, isTrue);
    expect(gateway.scheduleCalls, calls);
    expect(gateway.pending, hasLength(2));
  });

  test(
    'editing a subscription reschedules and cancels stale reminders',
    () async {
      await emit(
        list: [sub(id: 'a', start: '2026-01-15')],
        p: prefs(),
      );
      await sync().sync();
      final before = gateway.pending.keys.toSet();
      await emit(
        list: [sub(id: 'a', start: '2026-01-20')],
      );
      await sync().sync();
      final after = gateway.pending.keys.toSet();
      expect(after.intersection(before), isEmpty);
      expect(gateway.pending.values.first.date.toIso(), '2026-09-17');
    },
  );

  test('changing lead time reschedules', () async {
    await emit(
      list: [sub(id: 'a', start: '2026-01-15')],
      p: prefs(lead: 3),
    );
    await sync().sync();
    await emit(p: prefs(lead: 1));
    await sync().sync();
    expect(
      gateway.pending.values.map((r) => r.date.toIso()).first,
      '2026-09-14',
    );
  });

  test('deleting or cancelling a subscription removes its reminders', () async {
    await emit(
      list: [
        sub(id: 'a', start: '2026-01-15'),
        sub(id: 'b', start: '2026-01-20'),
      ],
      p: prefs(),
    );
    await sync().sync();
    await emit(
      list: [
        sub(id: 'b', start: '2026-01-20', status: SubscriptionStatus.cancelled),
      ],
    );
    await sync().sync();
    expect(gateway.pending, isEmpty);
  });

  test('disabling notifications clears everything', () async {
    await emit(
      list: [sub(id: 'a', start: '2026-01-15')],
      p: prefs(),
    );
    await sync().sync();
    await emit(p: prefs(enabled: false));
    await sync().sync();
    expect(gateway.pending, isEmpty);
  });

  test('reminders lost after a reboot are restored on the next sync', () async {
    await emit(
      list: [sub(id: 'a', start: '2026-01-15')],
      p: prefs(),
    );
    await sync().sync();
    gateway.simulateRebootLoss();
    final r = await sync().sync();
    expect(r.skipped, isFalse);
    expect(gateway.pending, hasLength(2));
  });

  test('permission denied is reported and nothing crashes', () async {
    gateway.grantOnRequest = false;
    gateway.granted = false;
    expect(await sync().requestPermission(), isFalse);
    expect(
      await container.read(notificationPermissionProvider.future),
      isFalse,
    );
  });

  test(
    'a custom 14-day lead schedules 14 days early without duplicates',
    () async {
      await emit(
        list: [sub(id: 'a', start: '2026-01-30')],
        p: prefs(lead: 3),
      );
      await sync().sync();
      final count = gateway.pending.length;
      await emit(p: prefs(lead: 14));
      await sync().sync();
      // Renewal 2026-09-30 minus 14 days.
      expect(
        gateway.pending.values.map((r) => r.date.toIso()),
        contains('2026-09-16'),
      );
      expect(gateway.pending, hasLength(count));
    },
  );

  test('pausing removes reminders and resuming restores them', () async {
    await emit(
      list: [sub(id: 'a', start: '2026-01-15')],
      p: prefs(),
    );
    await sync().sync();
    final original = gateway.pending.keys.toSet();
    await emit(
      list: [
        sub(id: 'a', start: '2026-01-15', status: SubscriptionStatus.paused),
      ],
    );
    await sync().sync();
    expect(gateway.pending, isEmpty);
    await emit(
      list: [sub(id: 'a', start: '2026-01-15')],
    );
    await sync().sync();
    expect(gateway.pending.keys.toSet(), original);
  });

  test('scheduling failures are reported and retried, not hidden', () async {
    await emit(
      list: [sub(id: 'a', start: '2026-01-15')],
      p: prefs(),
    );
    gateway.failSchedule = true;
    final failed = await sync().sync();
    expect(failed.failed, 2);
    expect(failed.scheduled, 0);
    expect(
      container.read(reminderHealthProvider),
      contains('could not be scheduled'),
    );
    // The failed plan is not remembered as done: the next sync retries.
    gateway.failSchedule = false;
    final retry = await sync().sync();
    expect(retry.skipped, isFalse);
    expect(gateway.pending, hasLength(2));
    expect(container.read(reminderHealthProvider), isNull);
  });

  test(
    'the first sync after a relaunch re-registers alarms the OS dropped',
    () async {
      await emit(
        list: [sub(id: 'a', start: '2026-01-15')],
        p: prefs(),
      );
      await sync().sync();
      expect((await sync().sync()).skipped, isTrue);
      // New process (relaunch after force-stop): same saved settings and the
      // plugin still lists the ids, but the OS alarms may be gone.
      final local = container.read(localSettingsProvider);
      final relaunched = ProviderContainer(
        overrides: [
          localSettingsProvider.overrideWithValue(local),
          notificationGatewayProvider.overrideWithValue(
            gateway as NotificationGateway,
          ),
          clockProvider.overrideWithValue(() => DateTime(2026, 9, 10, 8)),
          subscriptionsProvider.overrideWith((ref) => subs.stream),
          profileProvider.overrideWith((ref) => profile.stream),
        ],
      );
      addTearDown(relaunched.dispose);
      relaunched.listen(subscriptionsProvider, (_, _) {});
      relaunched.listen(profileProvider, (_, _) {});
      await emit(
        list: [sub(id: 'a', start: '2026-01-15')],
        p: prefs(),
      );
      relaunched.read(subscriptionsProvider);
      relaunched.read(profileProvider);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final calls = gateway.scheduleCalls;
      final first = await relaunched.read(reminderSyncProvider).sync();
      expect(first.skipped, isFalse);
      expect(gateway.scheduleCalls, calls + 2);
      expect(gateway.pending, hasLength(2)); // replaced, not duplicated
      expect(
        (await relaunched.read(reminderSyncProvider).sync()).skipped,
        isTrue,
      );
    },
  );

  test('clearAll on sign-out empties the OS set', () async {
    await emit(
      list: [sub(id: 'a', start: '2026-01-15')],
      p: prefs(),
    );
    await sync().sync();
    await sync().clearAll();
    expect(gateway.pending, isEmpty);
  });
}
