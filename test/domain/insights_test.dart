import 'package:flutter_test/flutter_test.dart';
import 'package:onevault/core/utils/local_date.dart';
import 'package:onevault/features/analytics/domain/insights.dart';
import 'package:onevault/features/subscriptions/domain/billing.dart';
import 'package:onevault/features/subscriptions/domain/subscription.dart';
import 'package:onevault/features/subscriptions/domain/subscription_event.dart';

import 'billing_test.dart' show d, sub;

void main() {
  final today = d('2026-09-10');

  final ledger = [
    sub(
      id: 'n',
      amount: 110000,
      start: '2026-01-06',
    ).copyWith(category: SubscriptionCategory.streaming),
    sub(
      id: 's',
      amount: 34900,
      start: '2026-01-10',
    ).copyWith(category: SubscriptionCategory.music),
    sub(
      id: 'g',
      amount: 65000,
      start: '2026-04-02',
    ).copyWith(category: SubscriptionCategory.cloud),
    sub(
      id: 'y',
      amount: 1200000,
      interval: BillingInterval.yearly,
      start: '2026-08-15',
    ).copyWith(category: SubscriptionCategory.software),
    sub(id: 'u', amount: 999, currency: 'USD', start: '2026-02-20'),
    sub(
      id: 'c',
      amount: 50000,
      status: SubscriptionStatus.cancelled,
      start: '2026-01-01',
      cancelledOn: '2026-07-01',
    ),
    sub(
      id: 't',
      amount: 30000,
      status: SubscriptionStatus.trial,
      start: '2026-09-01',
      first: '2026-09-20',
      trialEnd: '2026-09-20',
    ),
  ];

  test('totals equal the sum of the ledger\'s actual monthly charges', () {
    for (final range in InsightRange.values) {
      final x = Insights.compute(
        ledger,
        today,
        range,
        preferredCurrency: 'PKR',
      );
      var expected = 0;
      for (var i = 0; i < range.months; i++) {
        expected +=
            Billing.billedInMonth(
              ledger,
              YearMonth.of(today).add(-i),
            )['PKR']?.minor ??
            0;
      }
      expect(
        x.byCurrency['PKR']!.totalBilledMinor,
        expected,
        reason: range.name,
      );
      expect(x.from, YearMonth.of(today).add(-(range.months - 1)).first);
    }
  });

  test('currencies are reported separately and never summed', () {
    final x = Insights.compute(
      ledger,
      today,
      InsightRange.months6,
      preferredCurrency: 'PKR',
    );
    expect(x.byCurrency.keys.toSet(), {'PKR', 'USD'});
    final usd = x.byCurrency['USD']!;
    expect(usd.totalBilledMinor, 999 * 6); // Apr..Sep, one charge per month
    expect(usd.runRateMonthlyMinor, 999);
    expect(x.primaryCurrency, 'PKR');
  });

  test('run rate counts active paid subscriptions only, yearly normalised', () {
    final pkr = Insights.compute(
      ledger,
      today,
      InsightRange.month,
      preferredCurrency: 'PKR',
    ).byCurrency['PKR']!;
    expect(pkr.runRateMonthlyMinor, 110000 + 34900 + 65000 + 100000);
    expect(pkr.runRateYearlyMinor, (110000 + 34900 + 65000) * 12 + 1200000);
  });

  test('change vs the previous period and monthly average', () {
    final x = Insights.compute(
      ledger,
      today,
      InsightRange.month,
      preferredCurrency: 'PKR',
    );
    final pkr = x.byCurrency['PKR']!;
    // September counts every charge dated in the month, including scheduled
    // ones: n, s, g (209900) plus the trial's first charge on Sep 20 (30000).
    // August: n, s, g and the yearly plan (1200000); the cancelled plan
    // stopped on Jul 1.
    expect(pkr.totalBilledMinor, 209900 + 30000);
    expect(pkr.previousBilledMinor, 209900 + 1200000);
    expect(pkr.changePermille, lessThan(0));
    expect(pkr.averageMonthlyMinor, 209900 + 30000);
    expect(pkr.series, hasLength(6)); // short ranges still show a 6-month trend
    expect(pkr.series.last.$1, YearMonth.of(today));
  });

  test('category and top-subscription percentages sum to exactly 100', () {
    final pkr = Insights.compute(
      ledger,
      today,
      InsightRange.months3,
      preferredCurrency: 'PKR',
    ).byCurrency['PKR']!;
    expect(pkr.categories.fold<int>(0, (a, c) => a + c.percent), 100);
    expect(pkr.top.fold<int>(0, (a, t) => a + t.percent), 100);
    expect(pkr.categories.first.category, SubscriptionCategory.streaming);
    expect(pkr.top.first.subscription.id, 'n');
  });

  test('largest remainder rounding', () {
    expect(largestRemainderPercents([1, 1, 1]), [34, 33, 33]);
    expect(largestRemainderPercents([0, 0]), [0, 0]);
    expect(largestRemainderPercents([]), isEmpty);
    expect(largestRemainderPercents([2, 1]).fold<int>(0, (a, b) => a + b), 100);
  });

  test('counts, new and cancelled in period, upcoming charges', () {
    final x = Insights.compute(
      ledger,
      today,
      InsightRange.months3,
      preferredCurrency: 'PKR',
    );
    expect(x.activeCount, 5);
    expect(x.trialCount, 1);
    expect(x.cancelledCount, 1);
    expect(x.newInPeriod.map((s) => s.id).toSet(), {'y', 't'});
    expect(x.cancelledInPeriod.single.id, 'c');
    expect(
      x.upcoming.map((u) => u.$2).toList(),
      [...x.upcoming.map((u) => u.$2)]..sort(),
    );
    expect(x.upcoming.every((u) => today.daysUntil(u.$2) <= 30), isTrue);
  });

  test('price changes and trial conversions come from history events', () {
    final events = {
      'n': [
        SubscriptionEvent(
          type: EventType.priceChanged,
          amountMinor: 110000,
          previousAmountMinor: 95000,
          currency: 'PKR',
          at: DateTime(2026, 8, 20),
        ),
        SubscriptionEvent(
          type: EventType.priceChanged,
          amountMinor: 95000,
          previousAmountMinor: 90000,
          currency: 'PKR',
          at: DateTime(2025, 1, 1),
        ),
      ],
      's': [
        SubscriptionEvent(
          type: EventType.trialConverted,
          at: DateTime(2026, 9, 2),
        ),
      ],
    };
    final x = Insights.compute(
      ledger,
      today,
      InsightRange.months3,
      preferredCurrency: 'PKR',
      events: events,
    );
    expect(x.priceChanges.single.subscription.id, 'n');
    expect(x.priceChanges.single.change.newMinor, 110000);
    expect(x.trialConversions.single.id, 's');
  });

  test('an empty ledger produces no currency figures', () {
    final x = Insights.compute(
      const [],
      today,
      InsightRange.months6,
      preferredCurrency: 'PKR',
    );
    expect(x.byCurrency, isEmpty);
    expect(x.primary, isNull);
  });
}
