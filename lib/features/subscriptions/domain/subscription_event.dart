import 'subscription.dart';

enum EventType {
  created('Added'),
  imported('Imported'),
  updated('Details updated'),
  priceChanged('Price changed'),
  paused('Paused'),
  resumed('Resumed'),
  cancelled('Marked as cancelled'),
  reactivated('Reactivated'),
  archived('Archived'),
  unarchived('Restored from archive'),
  trialStarted('Free trial started'),
  trialConverted('Trial converted to paid');

  const EventType(this.label);
  final String label;
}

/// An append-only history entry under a subscription.
class SubscriptionEvent {
  const SubscriptionEvent({
    this.id = '',
    required this.type,
    this.at,
    this.amountMinor,
    this.previousAmountMinor,
    this.currency,
    this.fromStatus,
    this.toStatus,
    this.note,
  });

  final String id;
  final EventType type;

  /// Server time (null until the server confirms an offline write).
  final DateTime? at;
  final int? amountMinor;
  final int? previousAmountMinor;
  final String? currency;
  final SubscriptionStatus? fromStatus;
  final SubscriptionStatus? toStatus;
  final String? note;

  Map<String, Object?> toFirestore() => {
    'type': type.name,
    if (amountMinor != null) 'amountMinor': amountMinor,
    if (previousAmountMinor != null) 'previousAmountMinor': previousAmountMinor,
    if (currency != null) 'currency': currency,
    if (fromStatus != null) 'fromStatus': fromStatus!.name,
    if (toStatus != null) 'toStatus': toStatus!.name,
    if (note != null)
      'note': note!.length > 200 ? note!.substring(0, 200) : note,
  };

  static SubscriptionEvent fromFirestore(String id, Map<String, Object?> d) =>
      SubscriptionEvent(
        id: id,
        type: enumByName(EventType.values, d['type'], EventType.updated),
        at: d['at'] is DateTime ? d['at'] as DateTime : null,
        amountMinor: d['amountMinor'] as int?,
        previousAmountMinor: d['previousAmountMinor'] as int?,
        currency: d['currency'] as String?,
        fromStatus: d['fromStatus'] == null
            ? null
            : enumByName(
                SubscriptionStatus.values,
                d['fromStatus'],
                SubscriptionStatus.active,
              ),
        toStatus: d['toStatus'] == null
            ? null
            : enumByName(
                SubscriptionStatus.values,
                d['toStatus'],
                SubscriptionStatus.active,
              ),
        note: d['note'] as String?,
      );
}

/// Events describing what changed between [before] and [after]. Only
/// meaningful changes produce events; an unchanged save produces none.
List<SubscriptionEvent> diffEvents(Subscription before, Subscription after) {
  final events = <SubscriptionEvent>[];

  if (before.amountMinor != after.amountMinor ||
      before.currency != after.currency) {
    events.add(
      SubscriptionEvent(
        type: EventType.priceChanged,
        amountMinor: after.amountMinor,
        previousAmountMinor: before.currency == after.currency
            ? before.amountMinor
            : null,
        currency: after.currency,
        note: before.currency != after.currency
            ? 'Currency changed from ${before.currency}'
            : null,
      ),
    );
  }

  if (before.status != after.status) {
    final type = switch ((before.status, after.status)) {
      (_, SubscriptionStatus.paused) => EventType.paused,
      (SubscriptionStatus.paused, SubscriptionStatus.active) =>
        EventType.resumed,
      (_, SubscriptionStatus.cancelled) => EventType.cancelled,
      (SubscriptionStatus.cancelled, _) => EventType.reactivated,
      (SubscriptionStatus.trial, SubscriptionStatus.active) =>
        EventType.trialConverted,
      (_, SubscriptionStatus.trial) => EventType.trialStarted,
      _ => EventType.updated,
    };
    events.add(
      SubscriptionEvent(
        type: type,
        fromStatus: before.status,
        toStatus: after.status,
        amountMinor: after.amountMinor,
        currency: after.currency,
      ),
    );
  }

  if (before.archived != after.archived) {
    events.add(
      SubscriptionEvent(
        type: after.archived ? EventType.archived : EventType.unarchived,
      ),
    );
  }

  final detailsChanged =
      before.serviceName.trim() != after.serviceName.trim() ||
      before.plan.trim() != after.plan.trim() ||
      before.interval != after.interval ||
      before.category != after.category ||
      before.startDate != after.startDate ||
      before.firstBillingDate != after.firstBillingDate ||
      before.trialEndDate != after.trialEndDate ||
      (before.notes ?? '') != (after.notes ?? '') ||
      (before.website ?? '') != (after.website ?? '');
  if (detailsChanged) {
    final changed = <String>[
      if (before.serviceName.trim() != after.serviceName.trim()) 'name',
      if (before.plan.trim() != after.plan.trim()) 'plan',
      if (before.interval != after.interval) 'billing cycle',
      if (before.category != after.category) 'category',
      if (before.startDate != after.startDate ||
          before.firstBillingDate != after.firstBillingDate)
        'dates',
      if (before.trialEndDate != after.trialEndDate) 'trial end',
      if ((before.notes ?? '') != (after.notes ?? '')) 'notes',
      if ((before.website ?? '') != (after.website ?? '')) 'website',
    ];
    events.add(
      SubscriptionEvent(
        type: EventType.updated,
        note: 'Changed ${changed.join(', ')}',
      ),
    );
  }
  return events;
}

/// Initial history event for a new record.
SubscriptionEvent creationEvent(Subscription s) => SubscriptionEvent(
  type: s.source == SubscriptionSource.manual
      ? EventType.created
      : EventType.imported,
  amountMinor: s.amountMinor,
  currency: s.currency,
  toStatus: s.status,
  note: switch (s.source) {
    SubscriptionSource.manual => null,
    SubscriptionSource.receipt => 'From a receipt you reviewed',
    SubscriptionSource.gmail => 'From a Gmail receipt you reviewed',
  },
);
