import 'package:intl/intl.dart';

/// A calendar date without time or time zone (stored as `YYYY-MM-DD`).
/// Arithmetic is done in UTC so daylight-saving changes never shift days.
class LocalDate implements Comparable<LocalDate> {
  LocalDate(this.year, this.month, this.day)
    : assert(month >= 1 && month <= 12),
      assert(day >= 1 && day <= daysInMonth(year, month));

  final int year;
  final int month;
  final int day;

  factory LocalDate.fromDateTime(DateTime d) =>
      LocalDate(d.year, d.month, d.day);

  /// Today in the device's local time zone.
  factory LocalDate.today([DateTime Function() now = DateTime.now]) =>
      LocalDate.fromDateTime(now());

  static final _iso = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  /// Parses `YYYY-MM-DD`; returns null for malformed or impossible dates.
  static LocalDate? tryParse(String? s) {
    if (s == null) return null;
    final m = _iso.firstMatch(s);
    if (m == null) return null;
    final y = int.parse(m.group(1)!);
    final mo = int.parse(m.group(2)!);
    final d = int.parse(m.group(3)!);
    if (mo < 1 || mo > 12 || d < 1 || d > daysInMonth(y, mo)) return null;
    return LocalDate(y, mo, d);
  }

  static bool isLeapYear(int y) => (y % 4 == 0 && y % 100 != 0) || y % 400 == 0;

  static int daysInMonth(int y, int m) => switch (m) {
    2 => isLeapYear(y) ? 29 : 28,
    4 || 6 || 9 || 11 => 30,
    _ => 31,
  };

  DateTime get _utc => DateTime.utc(year, month, day);

  /// Local midnight of this date.
  DateTime toDateTime() => DateTime(year, month, day);

  LocalDate addDays(int days) =>
      LocalDate.fromDateTime(_utc.add(Duration(days: days)));

  /// Adds months, clamping the day to the end of shorter months.
  /// [anchorDay] keeps the original billing day (e.g. 31) across a short
  /// month so Jan 31 -> Feb 28 -> Mar 31 rather than drifting to the 28th.
  LocalDate addMonths(int months, {int? anchorDay}) {
    final total = year * 12 + (month - 1) + months;
    final y = total ~/ 12;
    final m = total % 12 + 1;
    final want = anchorDay ?? day;
    final dim = daysInMonth(y, m);
    return LocalDate(y, m, want > dim ? dim : want);
  }

  /// Whole days from this date to [other] (positive when [other] is later).
  int daysUntil(LocalDate other) => other._utc.difference(_utc).inDays;

  LocalDate get firstOfMonth => LocalDate(year, month, 1);
  LocalDate get lastOfMonth => LocalDate(year, month, daysInMonth(year, month));

  bool isBefore(LocalDate o) => compareTo(o) < 0;
  bool isAfter(LocalDate o) => compareTo(o) > 0;

  String toIso() =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}';

  /// "10 Sep 2026"
  String display() => DateFormat('dd MMM yyyy').format(_utc);

  /// "10 Sep"
  String displayShort() => DateFormat('d MMM').format(_utc);

  @override
  int compareTo(LocalDate o) => year != o.year
      ? year.compareTo(o.year)
      : month != o.month
      ? month.compareTo(o.month)
      : day.compareTo(o.day);

  @override
  bool operator ==(Object other) =>
      other is LocalDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => toIso();
}

/// A calendar month (for monthly reports and trend charts).
class YearMonth implements Comparable<YearMonth> {
  const YearMonth(this.year, this.month);

  factory YearMonth.of(LocalDate d) => YearMonth(d.year, d.month);

  final int year;
  final int month;

  YearMonth add(int months) {
    final total = year * 12 + (month - 1) + months;
    return YearMonth(total ~/ 12, total % 12 + 1);
  }

  LocalDate get first => LocalDate(year, month, 1);
  LocalDate get last =>
      LocalDate(year, month, LocalDate.daysInMonth(year, month));

  bool contains(LocalDate d) => d.year == year && d.month == month;

  /// "S" (single letter), "Sep", "September 2026".
  String letter() => DateFormat('MMM').format(DateTime.utc(year, month))[0];
  String short() => DateFormat('MMM').format(DateTime.utc(year, month));
  String long() => DateFormat('MMMM yyyy').format(DateTime.utc(year, month));

  @override
  int compareTo(YearMonth o) =>
      year != o.year ? year.compareTo(o.year) : month.compareTo(o.month);

  @override
  bool operator ==(Object other) =>
      other is YearMonth && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() => '$year-${month.toString().padLeft(2, '0')}';
}
