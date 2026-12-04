import '../../../core/constants/currencies.dart';
import '../../../core/utils/local_date.dart';
import '../../subscriptions/domain/service_catalog.dart';
import '../../subscriptions/domain/subscription.dart';
import 'receipt_extraction.dart';

/// Optional context that improves parsing (e.g. email sender).
class ParseHints {
  const ParseHints({
    this.senderName,
    this.senderDomain,
    this.subject,
    this.messageDate,
    this.preferredCurrency = Currencies.defaultCode,
    this.today,
  });

  final String? senderName;
  final String? senderDomain;
  final String? subject;

  /// When the email/receipt was sent; used if no date is printed.
  final LocalDate? messageDate;

  /// Used to resolve ambiguous symbols like "Rs".
  final String preferredCurrency;
  final LocalDate? today;
}

/// Deterministic, rule-based receipt parser. No AI and no network: the
/// same text always produces the same result, and every guess is marked.
abstract final class ReceiptParser {
  static ReceiptExtraction parse(
    String rawText, {
    ParseHints hints = const ParseHints(),
  }) {
    final text = rawText.replaceAll('\r', '');
    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final lower = '${hints.subject ?? ''}\n$text'.toLowerCase();

    final amounts = _amountCandidates(lines, hints.preferredCurrency);
    final (amount, currency) = _pickAmount(amounts);
    final dates = _dates(lines);
    final txDate = _transactionDate(dates, hints);
    final renewal = _keyedDate(dates, _renewalKeys);
    final trial = _isTrial(lower);
    var trialEnd = _keyedDate(dates, _trialKeys);
    if (trial && trialEnd.isMissing) {
      final days = RegExp(r'(\d{1,3})[\s-]*days?\s+(?:free\s+)?trial')
          .firstMatch(lower);
      final start = txDate.value;
      if (days != null && start != null) {
        trialEnd = Extracted(
          start.addDays(int.parse(days.group(1)!)),
          Confidence.uncertain,
          'Calculated from a ${days.group(1)}-day trial',
        );
      }
    }
    final interval = _interval(lower, txDate.value, renewal.value);
    final (merchant, serviceId, category) = _merchant(lines, lower, hints);
    final plan = _plan(lines);
    final kind = _kind(lower, interval.value != null || trial);

    return ReceiptExtraction(
      merchant: merchant,
      amountMinor: amount,
      currency: currency,
      transactionDate: txDate,
      interval: interval,
      renewalDate: renewal,
      isTrial: trial,
      trialEnd: trialEnd,
      plan: plan,
      kind: kind,
      serviceId: serviceId,
      category: category,
      amountCandidates: amounts,
      textLength: text.replaceAll(RegExp(r'\s'), '').length,
    );
  }

  // ---------------------------------------------------------------- amounts

  /// Currency markers. Ambiguous symbols map to a default but are flagged.
  static const _codes = {
    'PKR',
    'USD',
    'EUR',
    'GBP',
    'INR',
    'AED',
    'SAR',
    'BDT',
    'CAD',
    'AUD',
    'SGD',
    'MYR',
    'TRY',
    'CNY',
    'JPY',
    'KWD',
    'QAR',
    'CHF',
  };

  static final _moneyRe = RegExp(
    r'(?<pre>PKR|USD|EUR|GBP|INR|AED|SAR|BDT|CAD|AUD|SGD|MYR|TRY|CNY|JPY|KWD|QAR|CHF|US\$|CA\$|A\$|S\$|Rs\.?|₨|\$|€|£|₹|¥|RM|Tk)?\s?'
    r'(?<num>\d{1,3}(?:[,. ]\d{3})+(?:[.,]\d{1,3})?|\d+(?:[.,]\d{1,3})?)'
    r'\s?(?<post>PKR|USD|EUR|GBP|INR|AED|SAR|BDT|CAD|AUD|SGD|MYR|TRY|CNY|JPY|KWD|QAR|CHF|Rs\.?|€)?',
  );

  static (String, bool)? _currencyOf(String? token, String preferred) {
    if (token == null || token.isEmpty) return null;
    final t = token.replaceAll('.', '');
    if (_codes.contains(t)) return (t, true);
    return switch (t) {
      'US\$' => ('USD', true),
      'CA\$' => ('CAD', true),
      'A\$' => ('AUD', true),
      'S\$' => ('SGD', true),
      '€' => ('EUR', true),
      '£' => ('GBP', true),
      '₹' => ('INR', true),
      'RM' => ('MYR', true),
      'Tk' => ('BDT', true),
      // "$" is used by many currencies; "Rs" by PKR, INR, LKR, NPR.
      '\$' => ('USD', false),
      'Rs' || '₨' => (preferred == 'INR' ? 'INR' : 'PKR', false),
      '¥' => ('JPY', false),
      _ => null,
    };
  }

  static const _totalWords = [
    'grand total',
    'amount paid',
    'total paid',
    'you paid',
    'amount charged',
    'charged',
    'total due',
    'amount due',
    'total',
    'paid',
    'payment of',
    'price',
    'billed',
  ];
  static const _negativeWords = [
    'subtotal',
    'sub-total',
    'sub total',
    'tax',
    'vat',
    'gst',
    'discount',
    'saving',
    'you saved',
    'refund',
    'balance',
    'credit',
    'tip',
    'change',
    'shipping',
    'delivery',
    'fee',
    'previous',
    'card ending',
    'order #',
    'order no',
    'invoice no',
    'phone',
    'tel',
  ];

  static List<AmountCandidate> _amountCandidates(
    List<String> lines,
    String preferred,
  ) {
    final out = <AmountCandidate>[];
    for (final line in lines) {
      final lower = line.toLowerCase();
      // Skip lines that are clearly dates, times or identifiers.
      for (final m in _moneyRe.allMatches(line)) {
        final pre = m.namedGroup('pre');
        final post = m.namedGroup('post');
        final cur = _currencyOf(pre, preferred) ?? _currencyOf(post, preferred);
        final numText = m.namedGroup('num')!;
        if (cur == null && !_looksLikeMoney(numText, lower)) continue;
        final currency = cur?.$1 ?? preferred;
        final minor = _toMinor(numText, currency);
        if (minor == null || minor <= 0) continue;
        final numStart = line.indexOf(numText, m.start);
        if (_isDateOrTimeFragment(line, numStart, numStart + numText.length)) {
          continue;
        }
        var score = cur == null ? 0 : 2;
        if (cur?.$2 ?? false) score += 1;
        for (final w in _totalWords) {
          if (lower.contains(w)) {
            score += w.contains(' ') ? 6 : 4;
            break;
          }
        }
        for (final w in _negativeWords) {
          if (lower.contains(w)) {
            score -= 6;
            break;
          }
        }
        if (RegExp(r'/\s?(mo|month|yr|year|week)').hasMatch(lower) ||
            lower.contains('per month') ||
            lower.contains('per year')) {
          score += 3;
        }
        out.add(
          AmountCandidate(
            minor: minor,
            currency: currency,
            currencyExplicit: cur?.$2 ?? false,
            score: score,
            line: line,
          ),
        );
      }
    }
    out.sort((a, b) {
      final s = b.score.compareTo(a.score);
      return s != 0 ? s : b.minor.compareTo(a.minor);
    });
    return out;
  }

  /// Numbers without a currency only count when they have a decimal part
  /// and the line talks about money.
  static bool _looksLikeMoney(String num, String lowerLine) =>
      RegExp(r'[.,]\d{2}$').hasMatch(num) &&
      _totalWords.any(lowerLine.contains);

  /// True when the number is glued to another number by a date or time
  /// separator ("10/09", "14:30", "2026-09-10"). Separators next to letters
  /// ("/month", "Total:") do not count.
  static bool _isDateOrTimeFragment(String line, int start, int end) {
    bool isDigit(int i) =>
        i >= 0 && i < line.length && RegExp(r'\d').hasMatch(line[i]);
    const seps = {'/', ':', '-', '.'};
    final before = start > 0 ? line[start - 1] : '';
    final after = end < line.length ? line[end] : '';
    return (seps.contains(before) && isDigit(start - 2)) ||
        (seps.contains(after) && isDigit(end + 1));
  }

  /// Parses "1,100.50", "1.100,50", "1 100", "9,99", "349" into minor units.
  static int? _toMinor(String raw, String currency) {
    final digits = Currencies.of(currency).digits;
    var s = raw.replaceAll(' ', '');
    final lastComma = s.lastIndexOf(',');
    final lastDot = s.lastIndexOf('.');
    String whole;
    var frac = '';
    if (lastComma >= 0 && lastDot >= 0) {
      final decimalSep = lastComma > lastDot ? ',' : '.';
      final idx = decimalSep == ',' ? lastComma : lastDot;
      whole = s.substring(0, idx).replaceAll(RegExp(r'[.,]'), '');
      frac = s.substring(idx + 1);
    } else if (lastComma >= 0 || lastDot >= 0) {
      final sep = lastComma >= 0 ? ',' : '.';
      final idx = s.lastIndexOf(sep);
      final tail = s.substring(idx + 1);
      final occurrences = sep.allMatches(s).length;
      if (occurrences == 1 && tail.length <= digits && tail.length != 3) {
        whole = s.substring(0, idx);
        frac = tail;
      } else if (occurrences == 1 &&
          tail.length == 3 &&
          digits == 3 &&
          sep == '.') {
        whole = s.substring(0, idx);
        frac = tail;
      } else {
        whole = s.replaceAll(sep, '');
      }
    } else {
      whole = s;
    }
    if (whole.isEmpty || !RegExp(r'^\d+$').hasMatch(whole)) return null;
    if (frac.length > digits) return null;
    s = whole + frac.padRight(digits, '0');
    final v = int.tryParse(s);
    if (v == null || v > Subscription.maxAmountMinor) return null;
    return v;
  }

  static (Extracted<int>, Extracted<String>) _pickAmount(
    List<AmountCandidate> c,
  ) {
    if (c.isEmpty) {
      return (
        const Extracted.missing('No amount found'),
        const Extracted.missing('No currency found'),
      );
    }
    final best = c.first;
    // Competing keyword-backed amounts with different values are ambiguous.
    final rivals = c.where(
      (x) =>
          x.score == best.score &&
          (x.minor != best.minor || x.currency != best.currency),
    );
    final strong = best.score >= 6;
    final amountConf = strong && rivals.isEmpty
        ? Confidence.certain
        : Confidence.uncertain;
    final reason = rivals.isNotEmpty
        ? 'Several possible amounts'
        : (!strong ? 'No “total” label next to the amount' : null);
    final currencyConf = best.currencyExplicit
        ? Confidence.certain
        : Confidence.uncertain;
    return (
      Extracted(best.minor, amountConf, reason),
      Extracted(
        best.currency,
        currencyConf,
        best.currencyExplicit
            ? null
            : 'Currency symbol is ambiguous or missing',
      ),
    );
  }

  // ------------------------------------------------------------------ dates

  static const _months = {
    'jan': 1,
    'feb': 2,
    'mar': 3,
    'apr': 4,
    'may': 5,
    'jun': 6,
    'jul': 7,
    'aug': 8,
    'sep': 9,
    'sept': 9,
    'oct': 10,
    'nov': 11,
    'dec': 12,
  };

  static final _isoRe = RegExp(r'\b(\d{4})-(\d{1,2})-(\d{1,2})\b');
  static final _numRe = RegExp(r'\b(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{2,4})\b');
  static final _dmyText = RegExp(
    r'\b(\d{1,2})(?:st|nd|rd|th)?[\s\-]+([A-Za-z]{3,9})\.?,?[\s\-]+(\d{4})\b',
  );
  static final _mdyText = RegExp(
    r'\b([A-Za-z]{3,9})\.?\s+(\d{1,2})(?:st|nd|rd|th)?,?\s+(\d{4})\b',
  );

  static List<_FoundDate> _dates(List<String> lines) {
    final out = <_FoundDate>[];
    for (final line in lines) {
      for (final m in _isoRe.allMatches(line)) {
        final d = _make(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
        if (d != null) out.add(_FoundDate(d, line, ambiguous: false));
      }
      for (final m in _dmyText.allMatches(line)) {
        final mo = _months[m[2]!.toLowerCase().substring(0, 3)];
        final d = mo == null
            ? null
            : _make(int.parse(m[3]!), mo, int.parse(m[1]!));
        if (d != null) out.add(_FoundDate(d, line, ambiguous: false));
      }
      for (final m in _mdyText.allMatches(line)) {
        final key = m[1]!.toLowerCase();
        final mo = _months[key.length >= 3 ? key.substring(0, 3) : key];
        final d = mo == null
            ? null
            : _make(int.parse(m[3]!), mo, int.parse(m[2]!));
        if (d != null) out.add(_FoundDate(d, line, ambiguous: false));
      }
      for (final m in _numRe.allMatches(line)) {
        if (_isoRe.hasMatch(m[0]!)) continue;
        final a = int.parse(m[1]!);
        final b = int.parse(m[2]!);
        var y = int.parse(m[3]!);
        if (y < 100) y += 2000;
        // Day-first is the norm in Pakistan and most regions; month-first
        // only when the first number cannot be a month... or the second
        // cannot be one.
        if (a > 12 && b <= 12) {
          final d = _make(y, b, a);
          if (d != null) out.add(_FoundDate(d, line, ambiguous: false));
        } else if (b > 12 && a <= 12) {
          final d = _make(y, a, b);
          if (d != null) out.add(_FoundDate(d, line, ambiguous: false));
        } else {
          final d = _make(y, b, a);
          if (d != null) out.add(_FoundDate(d, line, ambiguous: a != b));
        }
      }
    }
    return out;
  }

  static LocalDate? _make(int y, int m, int d) {
    if (y < 2000 || y > 2100) return null;
    return LocalDate.tryParse(
      '${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}',
    );
  }

  static const _txKeys = [
    'date',
    'paid on',
    'order date',
    'invoice date',
    'billed on',
    'payment date',
    'transaction',
    'purchased',
  ];
  static const _renewalKeys = [
    'renew',
    'next billing',
    'next payment',
    'next charge',
    'expires',
    'valid until',
    'billing period ends',
    'next bill',
  ];
  static const _trialKeys = [
    'trial ends',
    'trial will end',
    'trial ending',
    'free until',
    'trial expires',
    'trial period ends',
    'trial end',
  ];

  static Extracted<LocalDate> _keyedDate(
    List<_FoundDate> dates,
    List<String> keys,
  ) {
    for (final d in dates) {
      final l = d.line.toLowerCase();
      if (keys.any(l.contains)) {
        return Extracted(
          d.date,
          d.ambiguous ? Confidence.uncertain : Confidence.certain,
          d.ambiguous ? 'Day and month could be swapped' : null,
        );
      }
    }
    return const Extracted.missing();
  }

  static Extracted<LocalDate> _transactionDate(
    List<_FoundDate> dates,
    ParseHints hints,
  ) {
    final notFuture = dates.where((d) {
      final l = d.line.toLowerCase();
      return !_renewalKeys.any(l.contains) && !_trialKeys.any(l.contains);
    }).toList();
    for (final d in notFuture) {
      if (_txKeys.any(d.line.toLowerCase().contains)) {
        return Extracted(
          d.date,
          d.ambiguous ? Confidence.uncertain : Confidence.certain,
          d.ambiguous ? 'Day and month could be swapped' : null,
        );
      }
    }
    if (notFuture.isNotEmpty) {
      final d = notFuture.first;
      return Extracted(d.date, Confidence.uncertain, 'Date not labelled');
    }
    if (hints.messageDate != null) {
      return Extracted(
        hints.messageDate,
        Confidence.uncertain,
        'Using the email date',
      );
    }
    return const Extracted.missing('No date found');
  }

  // ---------------------------------------------------------------- cycles

  static Extracted<BillingInterval> _interval(
    String lower,
    LocalDate? tx,
    LocalDate? renewal,
  ) {
    const rules = <(BillingInterval, List<String>)>[
      (
        BillingInterval.halfYearly,
        [
          'every 6 months',
          'semi-annual',
          'semiannual',
          'half-yearly',
          'half yearly',
          '6-month',
          '6 month plan',
          'biannual',
        ],
      ),
      (
        BillingInterval.quarterly,
        [
          'quarterly',
          'every 3 months',
          '3-month',
          '3 month plan',
          'per quarter',
        ],
      ),
      (
        BillingInterval.yearly,
        [
          'yearly',
          'annual',
          'annually',
          'per year',
          '/year',
          '/yr',
          'a year',
          '12 months',
          '1 year',
        ],
      ),
      (
        BillingInterval.weekly,
        ['weekly', 'per week', '/week', '/wk', 'every week'],
      ),
      (
        BillingInterval.monthly,
        [
          'monthly',
          'per month',
          '/month',
          '/mo',
          'a month',
          'every month',
          '1 month',
        ],
      ),
    ];
    final hits = <BillingInterval>{};
    for (final (interval, words) in rules) {
      if (words.any(lower.contains)) hits.add(interval);
    }
    if (hits.length == 1) return Extracted(hits.single, Confidence.certain);
    if (tx != null && renewal != null && renewal.isAfter(tx)) {
      final days = tx.daysUntil(renewal);
      final inferred = switch (days) {
        >= 6 && <= 8 => BillingInterval.weekly,
        >= 27 && <= 32 => BillingInterval.monthly,
        >= 88 && <= 93 => BillingInterval.quarterly,
        >= 180 && <= 185 => BillingInterval.halfYearly,
        >= 360 && <= 368 => BillingInterval.yearly,
        _ => null,
      };
      if (inferred != null) {
        return Extracted(
          inferred,
          Confidence.uncertain,
          'Inferred from the renewal date',
        );
      }
    }
    if (hits.length > 1) {
      // e.g. "billed annually, that's Rs 250 a month": prefer the billing word.
      final pick = hits.contains(BillingInterval.yearly)
          ? BillingInterval.yearly
          : hits.first;
      return Extracted(
        pick,
        Confidence.uncertain,
        'Several billing periods mentioned',
      );
    }
    return const Extracted.missing('Billing cycle not stated');
  }

  static bool _isTrial(String lower) => RegExp(
    r'free trial|trial (?:ends|period|will end|started|expires)|\d+[\s-]*days? (?:free )?trial|start(?:ed)? your trial',
  ).hasMatch(lower);

  // --------------------------------------------------------------- merchant

  static const _headerWords = {
    'receipt',
    'tax invoice',
    'invoice',
    'order confirmation',
    'thank you',
    'payment receipt',
    'your receipt',
    'sales receipt',
    'bill',
    'statement',
  };

  static (Extracted<String>, String?, SubscriptionCategory) _merchant(
    List<String> lines,
    String lower,
    ParseHints hints,
  ) {
    final catalog = matchCatalog(
      [
        hints.senderName,
        hints.senderDomain,
        hints.subject,
        lower,
      ].whereType<String>().join(' '),
    );
    if (catalog != null) {
      return (
        Extracted(catalog.name, Confidence.certain),
        catalog.id,
        catalog.category,
      );
    }
    final sender = hints.senderName?.trim();
    if (sender != null && sender.isNotEmpty) {
      return (
        Extracted(_clip(sender), Confidence.uncertain, 'From the sender name'),
        null,
        SubscriptionCategory.other,
      );
    }
    for (final l in lines.take(6)) {
      final clean = l.replaceAll(RegExp(r'[^A-Za-z0-9&.\-\s]'), '').trim();
      if (clean.length < 3 || !RegExp(r'[A-Za-z]{2,}').hasMatch(clean)) {
        continue;
      }
      if (_headerWords.contains(clean.toLowerCase())) continue;
      if (_moneyRe.firstMatch(l)?.group(0)?.trim() == l) continue;
      return (
        Extracted(
          _clip(clean),
          Confidence.uncertain,
          'Guessed from the first line',
        ),
        null,
        SubscriptionCategory.other,
      );
    }
    return (
      const Extracted.missing('Merchant not found'),
      null,
      SubscriptionCategory.other,
    );
  }

  static Extracted<String> _plan(List<String> lines) {
    for (final l in lines) {
      final m = RegExp(
        r'([A-Za-z0-9+ ]{2,40}?)\s+(?:plan|membership|subscription)\b',
        caseSensitive: false,
      ).firstMatch(l);
      if (m != null) {
        final name = m.group(1)!.trim();
        if (name.split(' ').length <= 5 &&
            !RegExp(
              r'^(your|the|this|a|our)$',
              caseSensitive: false,
            ).hasMatch(name)) {
          return Extracted(_clip(name), Confidence.uncertain);
        }
      }
    }
    return const Extracted.missing();
  }

  static ReceiptKind _kind(String lower, bool recurring) {
    if (recurring ||
        RegExp(r'subscription|membership|renew|recurring|auto-renew')
            .hasMatch(lower)) {
      return ReceiptKind.subscription;
    }
    if (RegExp(
      r'\bbill\b|utility|electricity|water bill|gas bill|amount due|due date|internet bill|mobile bill',
    ).hasMatch(lower)) {
      return ReceiptKind.bill;
    }
    return ReceiptKind.document;
  }

  static String _clip(String s) => s.length <= 80 ? s : s.substring(0, 80);
}

class _FoundDate {
  _FoundDate(this.date, this.line, {required this.ambiguous});
  final LocalDate date;
  final String line;
  final bool ambiguous;
}
