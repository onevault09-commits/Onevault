import '../../../core/utils/local_date.dart';
import 'subscription.dart';
import 'subscription_event.dart';

/// Normalises a service name for comparison ("Netflix Premium!" ->
/// "netflixpremium").
String normalizeServiceName(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

enum DuplicateStrength { exact, likely }

class DuplicateMatch {
  const DuplicateMatch(this.existing, this.strength, this.reason);
  final Subscription existing;
  final DuplicateStrength strength;
  final String reason;
}

/// Finds existing records that may describe the same subscription as
/// [candidate]. Advisory only: the user decides whether to save.
List<DuplicateMatch> findPossibleDuplicates(
  Subscription candidate,
  Iterable<Subscription> existing,
) {
  final name = normalizeServiceName(candidate.serviceName);
  final out = <DuplicateMatch>[];
  for (final s in existing) {
    if (s.id == candidate.id && s.id.isNotEmpty) continue;
    if (s.status == SubscriptionStatus.cancelled || s.archived) continue;
    if (candidate.sourceRef != null && candidate.sourceRef == s.sourceRef) {
      out.add(
        DuplicateMatch(
          s,
          DuplicateStrength.exact,
          'Already imported from the same source',
        ),
      );
      continue;
    }
    final other = normalizeServiceName(s.serviceName);
    final sameService =
        (candidate.serviceId != null && candidate.serviceId == s.serviceId) ||
        (name.isNotEmpty &&
            other.isNotEmpty &&
            (name == other ||
                (name.length >= 4 && other.contains(name)) ||
                (other.length >= 4 && name.contains(other))));
    if (!sameService) continue;
    final samePrice =
        s.currency == candidate.currency &&
        s.amountMinor == candidate.amountMinor;
    final samePlan =
        s.plan.trim().toLowerCase() == candidate.plan.trim().toLowerCase();
    if (samePrice && samePlan && s.interval == candidate.interval) {
      out.add(
        DuplicateMatch(
          s,
          DuplicateStrength.exact,
          'Same service, plan and price',
        ),
      );
    } else {
      out.add(
        DuplicateMatch(
          s,
          DuplicateStrength.likely,
          'Same service already tracked',
        ),
      );
    }
  }
  return out;
}

/// A recorded price change, newest first.
class PriceChange {
  const PriceChange({
    required this.previousMinor,
    required this.newMinor,
    required this.currency,
    this.at,
  });
  final int previousMinor;
  final int newMinor;
  final String currency;
  final DateTime? at;

  bool get isIncrease => newMinor > previousMinor;

  /// Percentage change in tenths of a percent, rounded half away from zero
  /// (e.g. 125 = 12.5%). Integer maths only.
  int get changePermille {
    if (previousMinor == 0) return 0;
    final diff = (newMinor - previousMinor) * 1000;
    final q = (diff.abs() * 2 + previousMinor) ~/ (2 * previousMinor);
    return diff < 0 ? -q : q;
  }
}

List<PriceChange> priceChanges(Iterable<SubscriptionEvent> events) {
  final list = events
      .where(
        (e) =>
            e.type == EventType.priceChanged &&
            e.amountMinor != null &&
            e.previousAmountMinor != null &&
            e.currency != null,
      )
      .map(
        (e) => PriceChange(
          previousMinor: e.previousAmountMinor!,
          newMinor: e.amountMinor!,
          currency: e.currency!,
          at: e.at,
        ),
      )
      .toList();
  list.sort(
    (a, b) => (b.at ?? DateTime(9999)).compareTo(a.at ?? DateTime(9999)),
  );
  return list;
}

/// Price-change warning for an observed amount (e.g. from a receipt) that
/// differs from what the ledger records. Never applied automatically.
PriceChange? observedPriceChange(
  Subscription s,
  int observedMinor,
  String observedCurrency,
) {
  if (observedCurrency != s.currency || observedMinor == s.amountMinor) {
    return null;
  }
  return PriceChange(
    previousMinor: s.amountMinor,
    newMinor: observedMinor,
    currency: s.currency,
  );
}

/// The most recent price change if it happened within [withinDays].
PriceChange? recentPriceChange(
  Iterable<SubscriptionEvent> events,
  LocalDate today, {
  int withinDays = 60,
}) {
  final list = priceChanges(events);
  if (list.isEmpty) return null;
  final at = list.first.at;
  if (at == null) return list.first;
  return LocalDate.fromDateTime(at).daysUntil(today) <= withinDays
      ? list.first
      : null;
}
