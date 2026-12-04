import 'subscription.dart';

/// Fields of a draft that came from automatic extraction and need review.
enum DraftField {
  serviceName,
  plan,
  amount,
  currency,
  interval,
  startDate,
  trialEnd,
  category,
}

/// A pre-filled subscription awaiting the user's review (receipt, Gmail).
/// Nothing is saved until the user confirms the form.
class SubscriptionDraft {
  const SubscriptionDraft({
    required this.subscription,
    this.uncertain = const {},
    this.missing = const {},
    this.sourceLabel,
    this.onSaved,
  });

  final Subscription subscription;

  /// Values that were extracted but might be wrong.
  final Set<DraftField> uncertain;

  /// Values that could not be found and were defaulted.
  final Set<DraftField> missing;

  /// e.g. "Scanned receipt" or "Gmail: receipt from Netflix".
  final String? sourceLabel;

  /// Called with the new subscription id after the user saves.
  final Future<void> Function(String subscriptionId)? onSaved;
}
