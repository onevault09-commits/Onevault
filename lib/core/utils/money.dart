import 'package:intl/intl.dart';

import '../constants/currencies.dart';

/// An amount in integer minor units of one ISO currency. Money is never
/// represented as a double and different currencies never combine.
class Money implements Comparable<Money> {
  const Money(this.minor, this.currency);

  final int minor;
  final String currency;

  static Money zero(String currency) => Money(0, currency);

  int get digits => Currencies.of(currency).digits;

  Money operator +(Money other) {
    _check(other);
    return Money(minor + other.minor, currency);
  }

  Money operator -(Money other) {
    _check(other);
    return Money(minor - other.minor, currency);
  }

  void _check(Money other) {
    if (other.currency != currency) {
      throw ArgumentError(
        'Cannot combine $currency with ${other.currency} without a rate.',
      );
    }
  }

  @override
  int compareTo(Money other) {
    _check(other);
    return minor.compareTo(other.minor);
  }

  @override
  bool operator ==(Object other) =>
      other is Money && other.minor == minor && other.currency == currency;

  @override
  int get hashCode => Object.hash(minor, currency);

  @override
  String toString() => format(this);

  /// Parses user input like "1,100.50" into minor units. Returns null for
  /// invalid input, negative values or too many decimals.
  static int? parseMinor(String input, String currency) {
    final digits = Currencies.of(currency).digits;
    final cleaned = input.trim().replaceAll(RegExp(r'[,\s]'), '');
    if (cleaned.isEmpty) return null;
    final m = RegExp(r'^(\d{1,12})(?:\.(\d*))?$').firstMatch(cleaned);
    if (m == null) return null;
    final whole = int.parse(m.group(1)!);
    final frac = m.group(2) ?? '';
    if (frac.length > digits) return null;
    final fracPadded = frac.padRight(digits, '0');
    var factor = 1;
    for (var i = 0; i < digits; i++) {
      factor *= 10;
    }
    return whole * factor + (digits == 0 ? 0 : int.parse(fracPadded));
  }

  /// Minor units to an editable decimal string ("1100.50", "1100").
  static String toInput(int minor, String currency) {
    final digits = Currencies.of(currency).digits;
    if (digits == 0) return '$minor';
    var factor = 1;
    for (var i = 0; i < digits; i++) {
      factor *= 10;
    }
    final whole = minor ~/ factor;
    final frac = (minor % factor).toString().padLeft(digits, '0');
    if (int.parse(frac) == 0) return '$whole';
    return '$whole.$frac';
  }
}

/// Formats money as "Rs 1,100" (or "Rs 1,100.50"; [forceDecimals] always
/// shows the minor digits, e.g. receipts "Rs 1,100.00").
String format(Money m, {bool forceDecimals = false, bool compact = false}) {
  final info = Currencies.of(m.currency);
  var factor = 1;
  for (var i = 0; i < info.digits; i++) {
    factor *= 10;
  }
  final negative = m.minor < 0;
  final abs = m.minor.abs();
  final whole = abs ~/ factor;
  final frac = abs % factor;
  final wholeStr = compact && whole >= 10000
      ? NumberFormat.compact(locale: 'en').format(whole)
      : NumberFormat.decimalPattern('en').format(whole);
  final showFrac = info.digits > 0 && !compact && (forceDecimals || frac != 0);
  final fracStr = showFrac
      ? '.${frac.toString().padLeft(info.digits, '0')}'
      : '';
  return '${negative ? '-' : ''}${info.symbol} $wholeStr$fracStr';
}

/// "1 trial", "2 trials", "1 price change" (English plurals).
String plural(int n, String singular, [String? pluralForm]) =>
    '$n ${n == 1 ? singular : (pluralForm ?? '${singular}s')}';
