import '../../../core/utils/local_date.dart';
import '../../../core/utils/money.dart';
import '../../subscriptions/domain/billing.dart';
import '../../subscriptions/domain/subscription.dart';

class UpcomingCharge {
  const UpcomingCharge(this.subscription, this.date, this.daysLeft);
  final Subscription subscription;
  final LocalDate date;
  final int daysLeft;
}

class MonthTotal {
  const MonthTotal(this.month, this.totals);
  final YearMonth month;
  final Map<String, Money> totals;

  int minorIn(String currency) => totals[currency]?.minor ?? 0;
}

/// Everything the Home dashboard shows, computed deterministically.
class DashboardSummary {
  const DashboardSummary({
    required this.runRate,
    required this.primaryCurrency,
    required this.history,
    required this.activeCount,
    required this.trialCount,
    required this.pausedCount,
    required this.cancelledCount,
    required this.upcoming,
    required this.trialsNeedingReview,
  });

  /// Monthly run rate of paid active subscriptions, per currency.
  final Map<String, Money> runRate;

  /// Currency shown as the headline (user preference when present).
  final String primaryCurrency;

  /// Amounts billed per month, oldest first, ending with the current month.
  final List<MonthTotal> history;
  final int activeCount;
  final int trialCount;
  final int pausedCount;
  final int cancelledCount;
  final List<UpcomingCharge> upcoming;
  final List<Subscription> trialsNeedingReview;

  Money get headline => runRate[primaryCurrency] ?? Money.zero(primaryCurrency);

  /// Other currencies shown separately (never converted).
  List<Money> get otherCurrencies => runRate.entries
      .where((e) => e.key != primaryCurrency)
      .map((e) => e.value)
      .toList();

  /// Change in billed amount (primary currency) this month vs last month,
  /// in tenths of a percent; null when last month had no charges.
  int? get billedChangePermille {
    if (history.length < 2) return null;
    final last = history[history.length - 2].minorIn(primaryCurrency);
    final now = history.last.minorIn(primaryCurrency);
    if (last == 0) return null;
    final diff = (now - last) * 1000;
    final q = (diff.abs() * 2 + last) ~/ (2 * last);
    return diff < 0 ? -q : q;
  }

  static DashboardSummary compute(
    List<Subscription> subs,
    LocalDate today, {
    required String preferredCurrency,
    int months = 6,
    int upcomingWindowDays = 30,
  }) {
    final listed = subs.where((s) => s.isListed).toList();
    final runRate = Billing.monthlyRunRate(listed);
    final primary = runRate.containsKey(preferredCurrency) || runRate.isEmpty
        ? preferredCurrency
        : (runRate.entries.toList()
                ..sort((a, b) => b.value.minor.compareTo(a.value.minor)))
              .first
              .key;
    final current = YearMonth.of(today);
    final history = [
      for (var i = months - 1; i >= 0; i--)
        MonthTotal(
          current.add(-i),
          Billing.billedInMonth(subs, current.add(-i)),
        ),
    ];
    final upcoming = <UpcomingCharge>[];
    for (final s in listed) {
      final next = Billing.nextCharge(s, today);
      if (next == null) continue;
      final days = today.daysUntil(next);
      if (days <= upcomingWindowDays) {
        upcoming.add(UpcomingCharge(s, next, days));
      }
    }
    upcoming.sort((a, b) => a.date.compareTo(b.date));
    int count(SubscriptionStatus st) =>
        listed.where((s) => s.status == st).length;
    return DashboardSummary(
      runRate: runRate,
      primaryCurrency: primary,
      history: history,
      activeCount: count(SubscriptionStatus.active),
      trialCount: count(SubscriptionStatus.trial),
      pausedCount: count(SubscriptionStatus.paused),
      cancelledCount: count(SubscriptionStatus.cancelled),
      upcoming: upcoming,
      trialsNeedingReview: listed
          .where((s) => Billing.trialNeedsReview(s, today))
          .toList(),
    );
  }
}
