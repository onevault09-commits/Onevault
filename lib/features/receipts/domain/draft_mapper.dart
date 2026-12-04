import '../../../core/utils/local_date.dart';
import '../../subscriptions/domain/subscription.dart';
import '../../subscriptions/domain/subscription_draft.dart';
import 'receipt_extraction.dart';

/// Turns an extraction into a subscription draft for the review form.
/// Every value that is not certain is listed so the form highlights it.
SubscriptionDraft draftFromExtraction(
  ReceiptExtraction x, {
  required SubscriptionSource source,
  required String fallbackCurrency,
  required LocalDate today,
  String? sourceRef,
  String? sourceLabel,
  Future<void> Function(String subscriptionId)? onSaved,
}) {
  final uncertain = <DraftField>{};
  final missing = <DraftField>{};
  void track(Extracted<Object> e, DraftField f) {
    if (e.isMissing) {
      missing.add(f);
    } else if (!e.isCertain) {
      uncertain.add(f);
    }
  }

  track(x.merchant, DraftField.serviceName);
  track(x.amountMinor, DraftField.amount);
  track(x.currency, DraftField.currency);
  track(x.interval, DraftField.interval);
  track(x.transactionDate, DraftField.startDate);
  if (x.plan.value != null) uncertain.add(DraftField.plan);
  if (x.serviceId == null) uncertain.add(DraftField.category);

  final start = x.transactionDate.value ?? today;
  final trial = x.isTrial;
  var trialEnd = x.trialEnd.value;
  if (trial) {
    track(x.trialEnd, DraftField.trialEnd);
    trialEnd ??= start.addDays(30);
  }
  // Anchor renewals on the next printed renewal date when it is consistent
  // with the start; otherwise on the transaction date.
  var anchor = trial ? (trialEnd ?? start) : start;
  final renewal = x.renewalDate.value;
  if (!trial && renewal != null && renewal.isAfter(start)) anchor = start;

  final sub = Subscription(
    id: '',
    serviceName: x.merchant.value ?? '',
    serviceId: x.serviceId,
    plan: x.plan.value ?? '',
    amountMinor: x.amountMinor.value ?? 0,
    currency: x.currency.value ?? fallbackCurrency,
    interval: x.interval.value ?? BillingInterval.monthly,
    startDate: start,
    firstBillingDate: anchor.isBefore(start) ? start : anchor,
    trialEndDate: trial ? trialEnd : null,
    category: x.category,
    status: trial ? SubscriptionStatus.trial : SubscriptionStatus.active,
    source: source,
    sourceRef: sourceRef,
  );
  return SubscriptionDraft(
    subscription: sub,
    uncertain: uncertain,
    missing: missing,
    sourceLabel: sourceLabel,
    onSaved: onSaved,
  );
}
