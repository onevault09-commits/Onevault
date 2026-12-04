import 'package:flutter_test/flutter_test.dart';
import 'package:onevault/core/utils/money.dart';
import 'package:onevault/features/dashboard/domain/dashboard_summary.dart';
import 'package:onevault/features/subscriptions/application/ledger_providers.dart';
import 'package:onevault/features/subscriptions/domain/subscription.dart';

import 'billing_test.dart' show d, sub;

void main() {
  final today = d('2026-09-10');

  test('summary keeps currencies separate and counts statuses', () {
    final s = DashboardSummary.compute(
      [
        sub(id: 'a', amount: 110000, start: '2026-04-06'),
        sub(id: 'b', amount: 34900, start: '2026-04-20'),
        sub(id: 'c', amount: 999, currency: 'USD', start: '2026-04-01'),
        sub(
          id: 't',
          amount: 50000,
          status: SubscriptionStatus.trial,
          start: '2026-09-01',
          first: '2026-09-15',
          trialEnd: '2026-09-15',
        ),
        sub(
          id: 'x',
          status: SubscriptionStatus.cancelled,
          cancelledOn: '2026-06-01',
          start: '2026-01-01',
        ),
      ],
      today,
      preferredCurrency: 'PKR',
    );
    expect(s.headline, const Money(144900, 'PKR'));
    expect(s.otherCurrencies, [const Money(999, 'USD')]);
    expect(s.activeCount, 3);
    expect(s.trialCount, 1);
    expect(s.cancelledCount, 1);
    expect(s.history, hasLength(6));
    expect(s.history.last.month.month, 9);
    // Upcoming within 30 days, soonest first: trial (15th), b (20th), c (Oct 1), a (Oct 6).
    expect(s.upcoming.map((u) => u.subscription.id).toList(), [
      't',
      'b',
      'c',
      'a',
    ]);
    expect(s.upcoming.first.daysLeft, 5);
  });

  test('billed change vs last month in permille', () {
    final s = DashboardSummary.compute(
      [
        sub(id: 'a', amount: 1000, start: '2026-01-05'),
        sub(id: 'b', amount: 120, start: '2026-09-02'),
      ],
      today,
      preferredCurrency: 'PKR',
    );
    expect(s.billedChangePermille, 120); // 1000 -> 1120 = +12%
  });

  test(
    'headline falls back to the largest currency when preference is absent',
    () {
      final s = DashboardSummary.compute(
        [sub(id: 'a', currency: 'USD')],
        today,
        preferredCurrency: 'PKR',
      );
      expect(s.primaryCurrency, 'USD');
    },
  );

  test('trials past their end are flagged for review, not changed', () {
    final t = sub(
      id: 't',
      status: SubscriptionStatus.trial,
      start: '2026-08-01',
      first: '2026-09-01',
      trialEnd: '2026-09-01',
    );
    final s = DashboardSummary.compute([t], today, preferredCurrency: 'PKR');
    expect(s.trialsNeedingReview.single.status, SubscriptionStatus.trial);
  });

  test('ledger filter: search, status, category, archived and sort', () {
    final list = [
      sub(id: 'n', start: '2026-01-20').copyWith(
        serviceName: 'Netflix',
        category: SubscriptionCategory.streaming,
      ),
      sub(
        id: 's',
        start: '2026-01-12',
        amount: 5,
      ).copyWith(serviceName: 'Spotify', category: SubscriptionCategory.music),
      sub(
        id: 'p',
        status: SubscriptionStatus.paused,
      ).copyWith(serviceName: 'Notion'),
      sub(id: 'z', archived: true).copyWith(serviceName: 'Zoom'),
    ];
    expect(
      applyLedgerFilter(list, const LedgerFilter(), today).map((s) => s.id),
      ['s', 'n', 'p'],
    );
    expect(
      applyLedgerFilter(
        list,
        const LedgerFilter(query: 'spot'),
        today,
      ).single.id,
      's',
    );
    expect(
      applyLedgerFilter(
        list,
        const LedgerFilter(status: SubscriptionStatus.paused),
        today,
      ).single.id,
      'p',
    );
    expect(
      applyLedgerFilter(
        list,
        const LedgerFilter(category: SubscriptionCategory.streaming),
        today,
      ).single.id,
      'n',
    );
    expect(
      applyLedgerFilter(
        list,
        const LedgerFilter(sort: LedgerSort.name),
        today,
      ).map((s) => s.id),
      ['n', 'p', 's'],
    );
    expect(
      applyLedgerFilter(list, const LedgerFilter(query: 'zoom'), today),
      isEmpty,
    );
  });
}
