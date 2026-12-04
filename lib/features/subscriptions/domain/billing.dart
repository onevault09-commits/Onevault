import '../../../core/utils/local_date.dart';
import '../../../core/utils/money.dart';
import 'subscription.dart';

/// Deterministic billing calculations. No AI, no floating-point money.
abstract final class Billing {
  /// The [k]-th billing date (k = 0 is the anchor). Month-based intervals
  /// keep the anchor's day, clamped to the month's last day.
  static LocalDate occurrence(
    LocalDate anchor,
    BillingInterval interval,
    int k,
  ) {
    if (interval == BillingInterval.weekly) return anchor.addDays(7 * k);
    return anchor.addMonths(interval.months * k, anchorDay: anchor.day);
  }

  /// First billing date on or after [from].
  static LocalDate nextOnOrAfter(
    LocalDate anchor,
    BillingInterval interval,
    LocalDate from,
  ) {
    if (!from.isAfter(anchor)) return anchor;
    int k;
    if (interval == BillingInterval.weekly) {
      k = anchor.daysUntil(from) ~/ 7;
    } else {
      final monthsApart =
          (from.year - anchor.year) * 12 + (from.month - anchor.month);
      k = monthsApart ~/ interval.months;
    }
    if (k < 0) k = 0;
    var d = occurrence(anchor, interval, k);
    while (d.isBefore(from)) {
      k++;
      d = occurrence(anchor, interval, k);
    }
    // Step back if the estimate overshot (never below the anchor).
    while (k > 0) {
      final prev = occurrence(anchor, interval, k - 1);
      if (prev.isBefore(from)) break;
      k--;
      d = prev;
    }
    return d;
  }

  /// Billing dates within [start, end] (inclusive).
  static List<LocalDate> occurrencesBetween(
    LocalDate anchor,
    BillingInterval interval,
    LocalDate start,
    LocalDate end,
  ) {
    final out = <LocalDate>[];
    var d = nextOnOrAfter(anchor, interval, start);
    var guard = 0;
    while (!d.isAfter(end) && guard++ < 1000) {
      out.add(d);
      d = nextOnOrAfter(anchor, interval, d.addDays(1));
    }
    return out;
  }

  /// When this subscription next charges, or null if it is not billing.
  /// A trial's first charge is its [Subscription.firstBillingDate] (by
  /// default the trial end date).
  static LocalDate? nextCharge(Subscription s, LocalDate today) {
    if (!s.status.isBilling || s.archived) return null;
    return nextOnOrAfter(s.firstBillingDate, s.interval, today);
  }

  /// Whether a charge on [date] belongs to the subscription's billing life
  /// (used for history and trends).
  static bool isChargeDate(Subscription s, LocalDate date) {
    if (date.isBefore(s.firstBillingDate)) return false;
    final stopped = switch (s.status) {
      SubscriptionStatus.cancelled => s.cancelledOn,
      SubscriptionStatus.paused => s.pausedOn,
      _ => null,
    };
    if (stopped != null && !date.isBefore(stopped)) return false;
    if (!s.status.isBilling && stopped == null) return false;
    return true;
  }

  /// Charges in a calendar month for this subscription.
  static List<LocalDate> chargesInMonth(Subscription s, YearMonth m) =>
      occurrencesBetween(
        s.firstBillingDate,
        s.interval,
        m.first,
        m.last,
      ).where((d) => isChargeDate(s, d)).toList();

  /// Price normalised to one month, rounded half-up to a minor unit.
  /// weekly x52/12, quarterly /3, half-yearly /6, yearly /12.
  static int monthlyEquivalentMinor(int amountMinor, BillingInterval interval) {
    final (num, den) = switch (interval) {
      BillingInterval.weekly => (52, 12),
      BillingInterval.monthly => (1, 1),
      BillingInterval.quarterly => (1, 3),
      BillingInterval.halfYearly => (1, 6),
      BillingInterval.yearly => (1, 12),
    };
    return (amountMinor * num * 2 + den) ~/ (2 * den);
  }

  /// Price normalised to one year.
  static int yearlyEquivalentMinor(int amountMinor, BillingInterval interval) =>
      switch (interval) {
        BillingInterval.weekly => amountMinor * 52,
        BillingInterval.monthly => amountMinor * 12,
        BillingInterval.quarterly => amountMinor * 4,
        BillingInterval.halfYearly => amountMinor * 2,
        BillingInterval.yearly => amountMinor,
      };

  /// Monthly run rate of paid, active subscriptions grouped by currency.
  /// Trials are excluded until they convert; currencies are never summed.
  static Map<String, Money> monthlyRunRate(Iterable<Subscription> subs) {
    final totals = <String, int>{};
    for (final s in subs) {
      if (s.archived || s.status != SubscriptionStatus.active) continue;
      totals[s.currency] =
          (totals[s.currency] ?? 0) +
          monthlyEquivalentMinor(s.amountMinor, s.interval);
    }
    return {for (final e in totals.entries) e.key: Money(e.value, e.key)};
  }

  /// Amounts actually billed in a month, by currency.
  static Map<String, Money> billedInMonth(
    Iterable<Subscription> subs,
    YearMonth m,
  ) {
    final totals = <String, int>{};
    for (final s in subs) {
      final n = chargesInMonth(s, m).length;
      if (n == 0) continue;
      totals[s.currency] = (totals[s.currency] ?? 0) + n * s.amountMinor;
    }
    return {for (final e in totals.entries) e.key: Money(e.value, e.key)};
  }

  /// Days until the next charge (0 = today), or null.
  static int? daysLeft(Subscription s, LocalDate today) {
    final next = nextCharge(s, today);
    return next == null ? null : today.daysUntil(next);
  }

  /// A trial whose end date has passed but which the user has not yet
  /// confirmed as converted or cancelled. Never changed automatically.
  static bool trialNeedsReview(Subscription s, LocalDate today) =>
      s.status == SubscriptionStatus.trial &&
      s.trialEndDate != null &&
      today.isAfter(s.trialEndDate!);
}
