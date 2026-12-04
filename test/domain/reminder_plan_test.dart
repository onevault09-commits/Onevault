import 'package:flutter_test/flutter_test.dart';
import 'package:onevault/features/reminders/domain/reminder_plan.dart';
import 'package:onevault/features/subscriptions/domain/subscription.dart';

import 'billing_test.dart' show d, sub;

void main() {
  final morning = DateTime(2026, 9, 10, 8); // before the 09:00 slot
  final evening = DateTime(2026, 9, 10, 20);

  test('renewal reminders respect lead days within the horizon', () {
    final plan = planReminders(
      [sub(start: '2026-01-15')],
      leadDays: 3,
      now: morning,
    );
    expect(plan.first.date, d('2026-09-12')); // 3 days before Sep 15
    expect(plan.first.kind, ReminderKind.renewal);
    expect(plan.first.title, contains('in 3 days'));
    // 60-day horizon from Sep 10 ends Nov 9, so Nov 12 is not yet planned.
    expect(plan.map((r) => r.date.toIso()), ['2026-09-12', '2026-10-12']);
  });

  test('same-day lead fires on the charge day', () {
    final plan = planReminders(
      [sub(start: '2026-01-15')],
      leadDays: 0,
      now: morning,
    );
    expect(plan.first.date, d('2026-09-15'));
    expect(plan.first.title, contains('today'));
  });

  test('never schedules in the past', () {
    // Charge on Sep 11 with 3-day lead -> reminder date Sep 8 is in the past.
    final plan = planReminders(
      [sub(start: '2026-08-11')],
      leadDays: 3,
      now: morning,
    );
    expect(plan.every((r) => !r.date.isBefore(d('2026-09-10'))), isTrue);
    expect(plan.first.date, d('2026-10-08'));
    // Today's 09:00 slot already passed in the evening.
    final late = planReminders(
      [sub(start: '2026-01-13')],
      leadDays: 3,
      now: evening,
    );
    expect(late.first.date, d('2026-10-10'));
  });

  test('trial end reminder, including a late lead window', () {
    final t = sub(
      start: '2026-09-01',
      first: '2026-09-12',
      status: SubscriptionStatus.trial,
      trialEnd: '2026-09-12',
      amount: 99900,
    );
    final plan = planReminders([t], leadDays: 7, now: morning);
    expect(plan.single.kind, ReminderKind.trialEnd);
    // 7 days before already passed -> remind today instead of never.
    expect(plan.single.date, d('2026-09-10'));
    expect(plan.single.title, contains('in 2 days'));
    expect(plan.single.body, contains('Rs 999'));
  });

  test('paused, cancelled and archived get no reminders', () {
    final plan = planReminders(
      [
        sub(id: 'a', status: SubscriptionStatus.paused),
        sub(id: 'b', status: SubscriptionStatus.cancelled),
        sub(id: 'c', archived: true),
      ],
      leadDays: 1,
      now: morning,
    );
    expect(plan, isEmpty);
  });

  test('ids are deterministic and unique', () {
    final subs = [
      sub(id: 'a', start: '2026-01-15'),
      sub(id: 'b', start: '2026-01-15', interval: BillingInterval.weekly),
    ];
    final p1 = planReminders(subs, leadDays: 1, now: morning);
    final p2 = planReminders(subs, leadDays: 1, now: morning);
    expect(p1.map((r) => r.id), p2.map((r) => r.id));
    expect(p1.map((r) => r.id).toSet().length, p1.length);
    expect(stableId('x'), stableId('x'));
    expect(stableId('x'), isNot(stableId('y')));
  });

  test('capped to stay within OS alarm limits', () {
    final subs = [
      for (var i = 0; i < 40; i++)
        sub(id: 's$i', start: '2026-01-01', interval: BillingInterval.weekly),
    ];
    expect(planReminders(subs, leadDays: 0, now: morning).length, 64);
  });
}
