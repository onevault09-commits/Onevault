import 'package:flutter_test/flutter_test.dart';
import 'package:onevault/features/subscriptions/domain/renewal_info.dart';
import 'package:onevault/features/subscriptions/domain/subscription.dart';

import 'billing_test.dart' show d, sub;

void main() {
  final today = d('2026-09-10');

  UpcomingRenewal upcoming(Subscription s) =>
      RenewalInfo.of(s, today) as UpcomingRenewal;

  test('renewal today shows Today and is urgent', () {
    final r = upcoming(sub(start: '2026-01-10'));
    expect(r.date, today);
    expect(r.daysLeft, 0);
    expect(r.daysValue, 'Today');
    expect(r.shortLabel, 'Renews today');
    expect(r.isUrgent, isTrue);
  });

  test('renewal tomorrow shows 1', () {
    final r = upcoming(sub(start: '2026-01-11'));
    expect(r.daysValue, '1');
    expect(r.shortLabel, '1 day left');
    expect(r.isUrgent, isTrue);
  });

  test('urgency threshold is 3 days', () {
    expect(upcoming(sub(start: '2026-01-13')).isUrgent, isTrue);
    expect(upcoming(sub(start: '2026-01-14')).isUrgent, isFalse);
    expect(upcoming(sub(start: '2026-01-14')).daysValue, '4');
  });

  test('a past anchor rolls forward, never past due or negative', () {
    // Billing day already passed this month -> next month, not "-5 days".
    final r = upcoming(sub(start: '2026-01-05'));
    expect(r.date, d('2026-10-05'));
    expect(r.daysLeft, 25);
    // Month-end anchor in a short month.
    expect(upcoming(sub(start: '2026-01-31')).date, d('2026-09-30'));
  });

  test('paused and cancelled never show a countdown', () {
    final p = RenewalInfo.of(
      sub(status: SubscriptionStatus.paused, pausedOn: '2026-08-01'),
      today,
    );
    expect(p, isA<RenewalStopped>());
    expect((p as RenewalStopped).reason, StopReason.paused);
    expect(p.since, d('2026-08-01'));
    final c = RenewalInfo.of(
      sub(status: SubscriptionStatus.cancelled, cancelledOn: '2026-07-01'),
      today,
    );
    expect((c as RenewalStopped).reason, StopReason.cancelled);
    expect(c.explanation, 'No further charges expected');
    final a = RenewalInfo.of(sub(archived: true), today);
    expect((a as RenewalStopped).reason, StopReason.archived);
  });

  test('a running trial counts down to its first charge (trial end)', () {
    final r = upcoming(
      sub(
        start: '2026-09-01',
        first: '2026-09-15',
        status: SubscriptionStatus.trial,
        trialEnd: '2026-09-15',
      ),
    );
    expect(r.isFirstCharge, isTrue);
    expect(r.dateLabel, 'First charge');
    expect(r.date, d('2026-09-15'));
    expect(r.daysLeft, 5);
  });

  test(
    'a trial charging later than its end date uses the first charge date',
    () {
      final r = upcoming(
        sub(
          start: '2026-09-01',
          first: '2026-09-20',
          status: SubscriptionStatus.trial,
          trialEnd: '2026-09-14',
        ),
      );
      expect(r.date, d('2026-09-20'));
    },
  );

  test('a trial ending today still counts down, not awaiting confirmation', () {
    final r = upcoming(
      sub(
        start: '2026-09-01',
        first: '2026-09-10',
        status: SubscriptionStatus.trial,
        trialEnd: '2026-09-10',
      ),
    );
    expect(r.daysValue, 'Today');
    expect(r.shortLabel, 'Charges today');
  });

  test('an ended, unconfirmed trial is not rolled to a future cycle', () {
    final r = RenewalInfo.of(
      sub(
        start: '2026-08-01',
        first: '2026-09-01',
        status: SubscriptionStatus.trial,
        trialEnd: '2026-09-01',
      ),
      today,
    );
    expect(r, isA<TrialAwaitingConfirmation>());
    expect((r as TrialAwaitingConfirmation).trialEnded, d('2026-09-01'));
    expect(r.firstCharge, d('2026-09-01'));
  });
}
