import '../../../core/utils/local_date.dart';
import '../../subscriptions/domain/subscription.dart';

/// How sure the parser is about a value. Anything not [certain] is
/// highlighted for the user and never saved without confirmation.
enum Confidence { certain, uncertain, missing }

/// A parsed value with its confidence and a short reason for the UI.
class Extracted<T> {
  const Extracted(this.value, this.confidence, [this.reason]);
  const Extracted.missing([this.reason])
    : value = null,
      confidence = Confidence.missing;

  final T? value;
  final Confidence confidence;
  final String? reason;

  bool get isCertain => confidence == Confidence.certain && value != null;
  bool get isMissing => value == null;
}

/// Kind of document, used for the Receipts filters.
enum ReceiptKind {
  subscription('Subscriptions'),
  document('Documents'),
  bill('Bills');

  const ReceiptKind(this.label);
  final String label;
}

/// An amount candidate found in the text.
class AmountCandidate {
  const AmountCandidate({
    required this.minor,
    required this.currency,
    required this.currencyExplicit,
    required this.score,
    required this.line,
  });

  final int minor;
  final String currency;

  /// True when an unambiguous code/symbol was printed next to the amount.
  final bool currencyExplicit;

  /// Higher when the line says "total", "amount paid", etc.
  final int score;
  final String line;
}

/// Everything the rule-based parser could find in a receipt or email.
class ReceiptExtraction {
  const ReceiptExtraction({
    required this.merchant,
    required this.amountMinor,
    required this.currency,
    required this.transactionDate,
    required this.interval,
    required this.renewalDate,
    required this.isTrial,
    required this.trialEnd,
    required this.plan,
    required this.kind,
    required this.serviceId,
    required this.category,
    required this.amountCandidates,
    required this.textLength,
  });

  final Extracted<String> merchant;
  final Extracted<int> amountMinor;
  final Extracted<String> currency;
  final Extracted<LocalDate> transactionDate;
  final Extracted<BillingInterval> interval;
  final Extracted<LocalDate> renewalDate;
  final bool isTrial;
  final Extracted<LocalDate> trialEnd;
  final Extracted<String> plan;
  final ReceiptKind kind;

  /// Catalogue match, when the merchant is a known service.
  final String? serviceId;
  final SubscriptionCategory category;

  /// All amounts seen, best first (for "pick the right amount" UI).
  final List<AmountCandidate> amountCandidates;

  /// Characters of recognised text; very short text suggests a blurry or
  /// unreadable image.
  final int textLength;

  /// Too little text to trust anything.
  bool get looksUnreadable => textLength < 20;

  /// Whether this looks like a recurring subscription or trial at all.
  bool get looksLikeSubscription =>
      kind == ReceiptKind.subscription || isTrial || interval.value != null;
}
