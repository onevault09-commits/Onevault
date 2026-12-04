import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:onevault/core/utils/local_date.dart';
import 'package:onevault/features/authentication/application/auth_providers.dart';
import 'package:onevault/features/reminders/application/reminder_sync.dart';
import 'package:onevault/features/reminders/data/fln_notification_gateway.dart';
import 'package:onevault/features/settings/data/local_settings.dart';
import 'package:onevault/features/settings/domain/user_profile.dart';
import 'package:onevault/features/subscriptions/application/ledger_providers.dart';
import 'package:onevault/features/subscriptions/domain/subscription.dart';
import 'package:onevault/shared/providers.dart';

/// Real Android notification scheduling (flutter_local_notifications on the
/// emulator), driven through ReminderSync exactly as the app does.
/// `REMINDERS_LEAVE_SCHEDULED=true` leaves the plan scheduled so the host
/// can reboot the emulator and inspect `dumpsys alarm`.
const _leave = bool.fromEnvironment('REMINDERS_LEAVE_SCHEDULED');

Subscription _sub(String id, LocalDate start, {SubscriptionStatus? status}) =>
    Subscription(
      id: id,
      serviceName: 'Netflix $id',
      amountMinor: 150000,
      currency: 'PKR',
      interval: BillingInterval.monthly,
      startDate: start,
      firstBillingDate: start,
      category: SubscriptionCategory.streaming,
      status: status ?? SubscriptionStatus.active,
    );

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late StreamController<List<Subscription>> subs;
  late StreamController<UserProfile?> profile;
  late ProviderContainer container;
  final gateway = FlnNotificationGateway();
  final now = DateTime.now();
  final today = LocalDate(now.year, now.month, now.day);

  UserProfile prefs(int lead) => UserProfile(
    uid: 'u1',
    displayName: 'U',
    email: 'u@example.com',
    reminderLeadDays: lead,
    notificationsEnabled: true,
    onboardingCompleted: true,
  );

  Future<void> emit({List<Subscription>? list, UserProfile? p}) async {
    if (list != null) subs.add(list);
    if (p != null) profile.add(p);
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }

  setUpAll(() async {
    await refreshLocalTimeZone();
    final local = await LocalSettings.create();
    subs = StreamController.broadcast();
    profile = StreamController.broadcast();
    container = ProviderContainer(
      overrides: [
        localSettingsProvider.overrideWithValue(local),
        notificationGatewayProvider.overrideWithValue(gateway),
        subscriptionsProvider.overrideWith((ref) => subs.stream),
        profileProvider.overrideWith((ref) => profile.stream),
      ],
    );
    container.listen(subscriptionsProvider, (_, _) {});
    container.listen(profileProvider, (_, _) {});
    await gateway.initialize();
    await gateway.cancelAll();
  });

  tearDownAll(() async {
    if (!_leave) await gateway.cancelAll();
    container.dispose();
    await subs.close();
    await profile.close();
  });

  ReminderSync sync() => container.read(reminderSyncProvider);

  testWidgets('permission is granted on this emulator', (_) async {
    expect(await gateway.areEnabled(), isTrue);
  });

  testWidgets('schedules, reschedules without duplicates and cancels', (
    _,
  ) async {
    // Renews in 10 days: with a 3-day lead the reminder is 7 days away.
    final start = today.addDays(10).addMonths(-2);
    await emit(
      list: [_sub('a', start), _sub('b', start.addDays(3))],
      p: prefs(3),
    );
    final first = await sync().sync(force: true);
    expect(first.failed, 0);
    final planned = {for (final r in sync().currentPlan()) r.id};
    expect(planned, isNotEmpty);
    expect(await gateway.pendingIds(), planned);

    // Same plan again: skipped, OS set unchanged.
    final again = await sync().sync();
    expect(again.skipped, isTrue);
    expect(await gateway.pendingIds(), planned);

    // Custom 14-day lead: replaced, not added.
    await emit(p: prefs(14));
    await sync().sync();
    final relead = {for (final r in sync().currentPlan()) r.id};
    expect(await gateway.pendingIds(), relead);
    // Unchanged renewals keep their id (replaced in place with the new
    // time); nothing stale is left and nothing is duplicated.
    expect(relead.intersection(planned), isNotEmpty);
    expect((await gateway.pendingIds()).length, relead.length);

    // Renewal date edited: old ids cancelled, new ones scheduled.
    await emit(
      list: [_sub('a', start.addDays(2)), _sub('b', start.addDays(3))],
    );
    await sync().sync();
    expect(await gateway.pendingIds(), {
      for (final r in sync().currentPlan()) r.id,
    });

    // Paused, then resumed.
    await emit(
      list: [
        _sub('a', start.addDays(2), status: SubscriptionStatus.paused),
        _sub('b', start.addDays(3)),
      ],
    );
    await sync().sync();
    expect((await gateway.pendingIds()).length, sync().currentPlan().length);
    expect(sync().currentPlan().every((r) => r.subscriptionId == 'b'), isTrue);
    await emit(
      list: [_sub('a', start.addDays(2)), _sub('b', start.addDays(3))],
    );
    await sync().sync();
    expect(sync().currentPlan().any((r) => r.subscriptionId == 'a'), isTrue);

    // Deleted / cancelled: their reminders are removed.
    await emit(
      list: [_sub('b', start.addDays(3), status: SubscriptionStatus.cancelled)],
    );
    final cleared = await sync().sync();
    debugPrint(
      'CLEAR plan=${sync().currentPlan().length} '
      'scheduled=${cleared.scheduled} cancelled=${cleared.cancelled} '
      'skipped=${cleared.skipped} '
      'health=${container.read(reminderHealthProvider)}',
    );
    expect(container.read(reminderHealthProvider), isNull);
    expect(await gateway.pendingIds(), isEmpty);

    // The scheduled wall-clock time is the planned day at 09:00 local.
    await emit(list: [_sub('a', start)], p: prefs(3));
    await sync().sync();
    final r = sync().currentPlan().first;
    final at = reminderInstant(r);
    expect(at.hour, 9);
    expect(at.isAfter(DateTime.now()), isTrue);
    // Leaves one plan scheduled when the host wants to check a reboot.
  });
}
