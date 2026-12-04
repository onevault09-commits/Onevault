import '../../../core/utils/local_date.dart';
import '../../../core/utils/money.dart';
import '../../subscriptions/domain/billing.dart';
import '../../subscriptions/domain/detection.dart' as detection;
import '../../subscriptions/domain/detection.dart' show PriceChange;
import '../../subscriptions/domain/subscription.dart';
import '../../subscriptions/domain/subscription_event.dart';

/// Period filters on the Insights screen.
enum InsightRange {
  month(1, 'Monthly'),
  months3(3, '3 Months'),
  months6(6, '6 Months'),
  year(12, 'Year');

  const InsightRange(this.months, this.label);
  final int months;
  final String label;
}

/// One slice of the category breakdown.
class CategoryShare {
  const CategoryShare(this.category, this.monthlyMinor, this.percent);
  final SubscriptionCategory category;
  final int monthlyMinor;

  /// Whole percent; all shares of one currency add up to exactly 100.
  final int percent;
}

/// A subscription ranked by monthly cost.
class TopSubscription {
  const TopSubscription(this.subscription, this.monthlyMinor, this.percent);
  final Subscription subscription;
  final int monthlyMinor;
  final int percent;
}

/// A recorded price change inside the selected period.
class PriceChangeItem {
  const PriceChangeItem(this.subscription, this.change);
  final Subscription subscription;
  final PriceChange change;
}

/// Figures for one currency. Currencies are never combined.
class CurrencyInsights {
  const CurrencyInsights({
    required this.currency,
    required this.totalBilledMinor,
    required this.previousBilledMinor,
    required this.averageMonthlyMinor,
    required this.runRateMonthlyMinor,
    required this.runRateYearlyMinor,
    required this.series,
    required this.categories,
    required this.top,
  });

  final String currency;

  /// Billed within the period.
  final int totalBilledMinor;

  /// Billed within the same-length period just before it.
  final int previousBilledMinor;
  final int averageMonthlyMinor;

  /// Current monthly cost of active paid subscriptions.
  final int runRateMonthlyMinor;
  final int runRateYearlyMinor;

  /// Billed per month, oldest first (at least six months for the trend).
  final List<(YearMonth, int)> series;
  final List<CategoryShare> categories;
  final List<TopSubscription> top;

  Money get total => Money(totalBilledMinor, currency);
  Money get averageMonthly => Money(averageMonthlyMinor, currency);
  Money get runRateMonthly => Money(runRateMonthlyMinor, currency);
  Money get runRateYearly => Money(runRateYearlyMinor, currency);

  /// Change vs the previous period in tenths of a percent, or null when the
  /// previous period had no charges.
  int? get changePermille {
    if (previousBilledMinor == 0) return null;
    final diff = (totalBilledMinor - previousBilledMinor) * 1000;
    final q =
        (diff.abs() * 2 + previousBilledMinor) ~/ (2 * previousBilledMinor);
    return diff < 0 ? -q : q;
  }
}

/// Deterministic analytics for the Insights screen and monthly reports.
/// No AI: every figure is computed from the ledger.
class Insights {
  const Insights({
    required this.range,
    required this.from,
    required this.to,
    required this.byCurrency,
    required this.primaryCurrency,
    required this.activeCount,
    required this.trialCount,
    required this.pausedCount,
    required this.cancelledCount,
    required this.newInPeriod,
    required this.cancelledInPeriod,
    required this.upcoming,
    required this.priceChanges,
    required this.trialConversions,
  });

  final InsightRange range;
  final LocalDate from;
  final LocalDate to;
  final Map<String, CurrencyInsights> byCurrency;
  final String primaryCurrency;
  final int activeCount;
  final int trialCount;
  final int pausedCount;
  final int cancelledCount;

  /// Subscriptions that started within the period.
  final List<Subscription> newInPeriod;

  /// Subscriptions marked cancelled within the period.
  final List<Subscription> cancelledInPeriod;

  /// Charges in the next 30 days, soonest first.
  final List<(Subscription, LocalDate)> upcoming;
  final List<PriceChangeItem> priceChanges;

  /// Trials confirmed as paid within the period.
  final List<Subscription> trialConversions;

  CurrencyInsights? get primary => byCurrency[primaryCurrency];

  static Insights compute(
    List<Subscription> all,
    LocalDate today,
    InsightRange range, {
    required String preferredCurrency,
    Map<String, List<SubscriptionEvent>> events = const {},
  }) {
    final listed = all.where((s) => !s.archived).toList();
    final current = YearMonth.of(today);
    final firstMonth = current.add(-(range.months - 1));
    final from = firstMonth.first;
    final to = current.last;
    final seriesLength = range.months < 6 ? 6 : range.months;

    // Every currency that appears in billing or the run rate.
    final currencies = <String>{for (final s in all) s.currency};
    final byCurrency = <String, CurrencyInsights>{};
    for (final cur in currencies) {
      final ofCur = all.where((s) => s.currency == cur).toList();
      int billed(YearMonth m) =>
          Billing.billedInMonth(ofCur, m)[cur]?.minor ?? 0;
      var total = 0;
      var previous = 0;
      for (var i = 0; i < range.months; i++) {
        total += billed(current.add(-i));
        previous += billed(current.add(-range.months - i));
      }
      final series = [
        for (var i = seriesLength - 1; i >= 0; i--)
          (current.add(-i), billed(current.add(-i))),
      ];
      final active = ofCur
          .where((s) => !s.archived && s.status == SubscriptionStatus.active)
          .toList();
      final monthly = {
        for (final s in active)
          s.id: Billing.monthlyEquivalentMinor(s.amountMinor, s.interval),
      };
      final runRate = monthly.values.fold<int>(0, (a, b) => a + b);
      final yearly = active.fold<int>(
        0,
        (a, s) => a + Billing.yearlyEquivalentMinor(s.amountMinor, s.interval),
      );
      if (total == 0 &&
          previous == 0 &&
          runRate == 0 &&
          series.every((e) => e.$2 == 0)) {
        continue;
      }

      final perCategory = <SubscriptionCategory, int>{};
      for (final s in active) {
        perCategory[s.category] =
            (perCategory[s.category] ?? 0) + monthly[s.id]!;
      }
      final catEntries = perCategory.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      final catPercents = largestRemainderPercents([
        for (final e in catEntries) e.value,
      ]);
      final topSorted = [...active]
        ..sort((a, b) => monthly[b.id]!.compareTo(monthly[a.id]!));
      final topPercents = largestRemainderPercents([
        for (final s in topSorted) monthly[s.id]!,
      ]);

      byCurrency[cur] = CurrencyInsights(
        currency: cur,
        totalBilledMinor: total,
        previousBilledMinor: previous,
        averageMonthlyMinor: (total * 2 + range.months) ~/ (2 * range.months),
        runRateMonthlyMinor: runRate,
        runRateYearlyMinor: yearly,
        series: series,
        categories: [
          for (var i = 0; i < catEntries.length; i++)
            CategoryShare(
              catEntries[i].key,
              catEntries[i].value,
              catPercents[i],
            ),
        ],
        top: [
          for (var i = 0; i < topSorted.length; i++)
            TopSubscription(
              topSorted[i],
              monthly[topSorted[i].id]!,
              topPercents[i],
            ),
        ],
      );
    }

    final primary =
        byCurrency.containsKey(preferredCurrency) || byCurrency.isEmpty
        ? preferredCurrency
        : (byCurrency.values.toList()..sort(
                (a, b) =>
                    b.runRateMonthlyMinor.compareTo(a.runRateMonthlyMinor),
              ))
              .first
              .currency;

    bool inPeriod(LocalDate d) => !d.isBefore(from) && !d.isAfter(to);
    bool atInPeriod(DateTime? at) =>
        at != null && inPeriod(LocalDate.fromDateTime(at.toLocal()));

    final upcoming = <(Subscription, LocalDate)>[];
    for (final s in listed) {
      final next = Billing.nextCharge(s, today);
      if (next != null && today.daysUntil(next) <= 30) upcoming.add((s, next));
    }
    upcoming.sort((a, b) => a.$2.compareTo(b.$2));

    final byId = {for (final s in all) s.id: s};
    final changes = <PriceChangeItem>[];
    final conversions = <Subscription>[];
    for (final entry in events.entries) {
      final s = byId[entry.key];
      if (s == null) continue;
      for (final c in detection.priceChanges(entry.value)) {
        if (atInPeriod(c.at)) changes.add(PriceChangeItem(s, c));
      }
      if (entry.value.any(
        (e) => e.type == EventType.trialConverted && atInPeriod(e.at),
      )) {
        conversions.add(s);
      }
    }
    changes.sort(
      (a, b) =>
          (b.change.at ?? DateTime(0)).compareTo(a.change.at ?? DateTime(0)),
    );

    int count(SubscriptionStatus st) =>
        listed.where((s) => s.status == st).length;
    return Insights(
      range: range,
      from: from,
      to: to,
      byCurrency: byCurrency,
      primaryCurrency: primary,
      activeCount: count(SubscriptionStatus.active),
      trialCount: count(SubscriptionStatus.trial),
      pausedCount: count(SubscriptionStatus.paused),
      cancelledCount: count(SubscriptionStatus.cancelled),
      newInPeriod: all.where((s) => inPeriod(s.startDate)).toList(),
      cancelledInPeriod: all
          .where((s) => s.cancelledOn != null && inPeriod(s.cancelledOn!))
          .toList(),
      upcoming: upcoming,
      priceChanges: changes,
      trialConversions: conversions,
    );
  }
}

/// Whole percentages that sum to exactly 100 (largest-remainder method),
/// in the same order as [values]. All zeros (or empty) gives all zeros.
List<int> largestRemainderPercents(List<int> values) {
  final total = values.fold<int>(0, (a, b) => a + b);
  if (total <= 0) return List.filled(values.length, 0);
  final floors = <int>[];
  final remainders = <(int, int)>[];
  for (var i = 0; i < values.length; i++) {
    final scaled = values[i] * 100;
    floors.add(scaled ~/ total);
    remainders.add((scaled % total, i));
  }
  var missing = 100 - floors.fold<int>(0, (a, b) => a + b);
  remainders.sort((a, b) {
    final c = b.$1.compareTo(a.$1);
    return c != 0 ? c : a.$2.compareTo(b.$2);
  });
  for (final (_, i) in remainders) {
    if (missing == 0) break;
    floors[i]++;
    missing--;
  }
  return floors;
}
