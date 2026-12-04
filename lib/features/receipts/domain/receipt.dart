import '../../../core/utils/local_date.dart';
import '../../../core/utils/money.dart';
import '../../subscriptions/domain/subscription.dart';
import 'receipt_extraction.dart';

enum ReceiptSource { camera, gallery, pdf, gmail, manual }

/// Receipt metadata stored in Firestore (`users/{uid}/receipts`). The file
/// itself stays on this device ([localFile] is a path relative to the app's
/// private receipts folder).
class Receipt {
  const Receipt({
    required this.id,
    required this.merchant,
    this.plan,
    this.amountMinor,
    this.currency,
    required this.date,
    required this.kind,
    this.category,
    this.subscriptionId,
    required this.source,
    this.localFile,
    this.note,
    this.createdAt,
  });

  final String id;
  final String merchant;
  final String? plan;
  final int? amountMinor;
  final String? currency;
  final LocalDate date;
  final ReceiptKind kind;
  final SubscriptionCategory? category;
  final String? subscriptionId;
  final ReceiptSource source;
  final String? localFile;
  final String? note;
  final DateTime? createdAt;

  Money? get money => amountMinor == null || currency == null
      ? null
      : Money(amountMinor!, currency!);

  Map<String, Object?> toFirestore() => {
    'merchant': merchant.trim().length > 80
        ? merchant.trim().substring(0, 80)
        : merchant.trim(),
    'plan': (plan == null || plan!.trim().isEmpty) ? null : plan!.trim(),
    'amountMinor': amountMinor,
    'currency': currency,
    'date': date.toIso(),
    'kind': kind.name,
    'category': category?.name,
    'subscriptionId': subscriptionId,
    'source': source.name,
    'localFile': localFile,
    'note': note,
  };

  static Receipt? fromFirestore(String id, Map<String, Object?> d) {
    final date = LocalDate.tryParse(d['date'] as String?);
    final merchant = d['merchant'];
    if (date == null || merchant is! String) return null;
    return Receipt(
      id: id,
      merchant: merchant,
      plan: d['plan'] as String?,
      amountMinor: d['amountMinor'] is int ? d['amountMinor'] as int : null,
      currency: d['currency'] as String?,
      date: date,
      kind: enumByName(ReceiptKind.values, d['kind'], ReceiptKind.document),
      category: d['category'] == null
          ? null
          : enumByName(
              SubscriptionCategory.values,
              d['category'],
              SubscriptionCategory.other,
            ),
      subscriptionId: d['subscriptionId'] as String?,
      source: enumByName(
        ReceiptSource.values,
        d['source'],
        ReceiptSource.manual,
      ),
      localFile: d['localFile'] as String?,
      note: d['note'] as String?,
      createdAt: d['createdAt'] is DateTime ? d['createdAt'] as DateTime : null,
    );
  }

  Receipt copyWith({String? subscriptionId}) => Receipt(
    id: id,
    merchant: merchant,
    plan: plan,
    amountMinor: amountMinor,
    currency: currency,
    date: date,
    kind: kind,
    category: category,
    subscriptionId: subscriptionId ?? this.subscriptionId,
    source: source,
    localFile: localFile,
    note: note,
    createdAt: createdAt,
  );
}

/// Same merchant, amount and date: very likely the same receipt imported
/// twice.
bool isSameReceipt(Receipt a, Receipt b) =>
    a.merchant.trim().toLowerCase() == b.merchant.trim().toLowerCase() &&
    a.amountMinor == b.amountMinor &&
    a.currency == b.currency &&
    a.date == b.date;
