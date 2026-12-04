import '../../../core/utils/local_date.dart';
import '../../subscriptions/domain/detection.dart';
import 'receipt.dart';
import 'receipt_extraction.dart';

enum ReceiptSort { newest, oldest, amount }

/// Filters (null kind = All), searches and sorts receipts.
List<Receipt> filterReceipts(
  List<Receipt> all, {
  ReceiptKind? kind,
  String query = '',
  ReceiptSort sort = ReceiptSort.newest,
}) {
  final q = normalizeServiceName(query);
  final out = all.where((r) {
    if (kind != null && r.kind != kind) return false;
    if (q.isEmpty) return true;
    return normalizeServiceName(
      '${r.merchant} ${r.plan ?? ''} ${r.category?.label ?? ''}',
    ).contains(q);
  }).toList();
  switch (sort) {
    case ReceiptSort.newest:
      out.sort((a, b) => b.date.compareTo(a.date));
    case ReceiptSort.oldest:
      out.sort((a, b) => a.date.compareTo(b.date));
    case ReceiptSort.amount:
      // Grouped by currency so amounts are never compared across currencies.
      out.sort((a, b) {
        final c = (a.currency ?? '').compareTo(b.currency ?? '');
        return c != 0 ? c : (b.amountMinor ?? 0).compareTo(a.amountMinor ?? 0);
      });
  }
  return out;
}

/// Groups already-sorted receipts by calendar month, preserving order.
List<(YearMonth, List<Receipt>)> groupByMonth(List<Receipt> sorted) {
  final groups = <(YearMonth, List<Receipt>)>[];
  for (final r in sorted) {
    final m = YearMonth.of(r.date);
    if (groups.isEmpty || groups.last.$1 != m) {
      groups.add((m, [r]));
    } else {
      groups.last.$2.add(r);
    }
  }
  return groups;
}
