import '../../../core/constants/currencies.dart';
import '../../receipts/domain/receipt.dart';
import '../../subscriptions/domain/subscription.dart';

/// Human-readable export (not a backup format). RFC 4180 CSV with
/// spreadsheet formula injection neutralised.
abstract final class DataExport {
  static String subscriptionsCsv(List<Subscription> subs) => _csv([
    [
      'service',
      'plan',
      'amount',
      'currency',
      'billing_cycle',
      'status',
      'category',
      'start_date',
      'first_billing_date',
      'trial_end_date',
      'cancelled_on',
      'paused_on',
      'archived',
      'source',
      'website',
      'notes',
    ],
    for (final s in subs)
      [
        s.serviceName,
        s.plan,
        decimal(s.amountMinor, s.currency),
        s.currency,
        s.interval.name,
        s.status.name,
        s.category.name,
        s.startDate.toIso(),
        s.firstBillingDate.toIso(),
        s.trialEndDate?.toIso() ?? '',
        s.cancelledOn?.toIso() ?? '',
        s.pausedOn?.toIso() ?? '',
        s.archived ? 'yes' : 'no',
        s.source.name,
        s.website ?? '',
        s.notes ?? '',
      ],
  ]);

  static String receiptsCsv(List<Receipt> receipts) => _csv([
    [
      'merchant',
      'plan',
      'amount',
      'currency',
      'date',
      'type',
      'category',
      'source',
      'linked_subscription',
    ],
    for (final r in receipts)
      [
        r.merchant,
        r.plan ?? '',
        r.amountMinor == null || r.currency == null
            ? ''
            : decimal(r.amountMinor!, r.currency!),
        r.currency ?? '',
        r.date.toIso(),
        r.kind.name,
        r.category?.name ?? '',
        r.source.name,
        r.subscriptionId == null ? 'no' : 'yes',
      ],
  ]);

  /// Exact decimal string from minor units ("1100.50", "1500" for JPY).
  static String decimal(int minor, String currency) {
    final digits = Currencies.of(currency).digits;
    if (digits == 0) return '$minor';
    final negative = minor < 0;
    final abs = minor.abs().toString().padLeft(digits + 1, '0');
    final whole = abs.substring(0, abs.length - digits);
    final frac = abs.substring(abs.length - digits);
    return '${negative ? '-' : ''}$whole.$frac';
  }

  /// Quotes a field per RFC 4180 and neutralises spreadsheet formulas.
  static String field(String value) {
    var v = value;
    if (v.isNotEmpty && const ['=', '+', '-', '@', '\t', '\r'].contains(v[0])) {
      v = "'$v";
    }
    final needsQuotes =
        v.contains(',') ||
        v.contains('"') ||
        v.contains('\n') ||
        v.contains('\r') ||
        v.contains("'");
    return needsQuotes ? '"${v.replaceAll('"', '""')}"' : v;
  }

  static String _csv(List<List<String>> rows) =>
      '${rows.map((r) => r.map(field).join(',')).join('\r\n')}\r\n';
}
