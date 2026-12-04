import '../../../core/utils/local_date.dart';
import '../../../core/utils/money.dart';
import '../../subscriptions/domain/billing.dart';
import '../../subscriptions/domain/subscription.dart';

enum ReminderKind { renewal, trialEnd }

/// A local notification OneVault intends to have scheduled.
class PlannedReminder {
  const PlannedReminder({
    required this.id,
    required this.kind,
    required this.subscriptionId,
    required this.date,
    required this.hour,
    required this.title,
    required this.body,
  });

  /// Deterministic id: the same subscription/kind/date always maps to the
  /// same id, so rescheduling replaces rather than duplicates.
  final int id;
  final ReminderKind kind;
  final String subscriptionId;

  /// Local calendar day and wall-clock hour to deliver (resolved in the
  /// device time zone at scheduling time, so DST is handled correctly).
  final LocalDate date;
  final int hour;
  final String title;
  final String body;

  String get signature => '$id|${date.toIso()}|$hour|$title|$body';
}

/// 31-bit FNV-1a hash: stable across runs and devices.
int stableId(String key) {
  var h = 0x811c9dc5;
  for (final unit in key.codeUnits) {
    h ^= unit;
    h = (h * 0x01000193) & 0xFFFFFFFF;
  }
  return h & 0x7FFFFFFF;
}

String _when(int days) => switch (days) {
  0 => 'today',
  1 => 'tomorrow',
  _ => 'in $days days',
};

/// Plans reminders for renewals and trial endings within [horizonDays].
/// Pure and deterministic; never schedules reminders in the past.
List<PlannedReminder> planReminders(
  Iterable<Subscription> subs, {
  required int leadDays,
  required DateTime now,
  int horizonDays = 60,
  int hour = 9,
  int maxReminders = 64,
}) {
  final today = LocalDate.fromDateTime(now);
  final horizon = today.addDays(horizonDays);
  final out = <PlannedReminder>[];

  bool inFuture(LocalDate d) =>
      d.isAfter(today) || (d == today && now.hour < hour);

  for (final s in subs) {
    if (s.archived) continue;
    final price = format(s.price);

    if (s.status == SubscriptionStatus.trial && s.trialEndDate != null) {
      final end = s.trialEndDate!;
      final remind = end.addDays(-leadDays);
      if (!end.isBefore(today) && !remind.isAfter(horizon)) {
        final date = remind.isBefore(today) ? today : remind;
        if (inFuture(date)) {
          final days = date.daysUntil(end);
          out.add(
            PlannedReminder(
              id: stableId('${s.id}|trial|${end.toIso()}'),
              kind: ReminderKind.trialEnd,
              subscriptionId: s.id,
              date: date,
              hour: hour,
              title: '${s.serviceName} trial ends ${_when(days)}',
              body:
                  'It may convert to $price per ${s.interval.per} on '
                  '${s.firstBillingDate.display()}. Cancel with the provider '
                  'if you do not want to continue.',
            ),
          );
        }
      }
    }

    if (s.status != SubscriptionStatus.active) continue;
    var charge = Billing.nextOnOrAfter(s.firstBillingDate, s.interval, today);
    while (!charge.addDays(-leadDays).isAfter(horizon)) {
      final remind = charge.addDays(-leadDays);
      if (inFuture(remind)) {
        final days = remind.daysUntil(charge);
        out.add(
          PlannedReminder(
            id: stableId('${s.id}|renewal|${charge.toIso()}'),
            kind: ReminderKind.renewal,
            subscriptionId: s.id,
            date: remind,
            hour: hour,
            title: '${s.serviceName} renews ${_when(days)}',
            body: '$price will be charged on ${charge.display()}.',
          ),
        );
      }
      charge = Billing.nextOnOrAfter(
        s.firstBillingDate,
        s.interval,
        charge.addDays(1),
      );
    }
  }
  out.sort((a, b) {
    final c = a.date.compareTo(b.date);
    return c != 0 ? c : a.id.compareTo(b.id);
  });
  // Deduplicate ids defensively and cap to stay within OS alarm limits.
  final seen = <int>{};
  return out.where((r) => seen.add(r.id)).take(maxReminders).toList();
}
