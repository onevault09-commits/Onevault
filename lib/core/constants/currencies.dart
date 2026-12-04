/// ISO-4217 currencies supported by OneVault with their minor-unit digits.
class CurrencyInfo {
  const CurrencyInfo(this.code, this.name, this.symbol, this.digits);

  final String code;
  final String name;
  final String symbol;

  /// Number of minor-unit digits (PKR 2, JPY 0, KWD 3).
  final int digits;
}

abstract final class Currencies {
  static const defaultCode = 'PKR';

  static const all = <CurrencyInfo>[
    CurrencyInfo('PKR', 'Pakistani Rupee', 'Rs', 2),
    CurrencyInfo('USD', 'US Dollar', r'$', 2),
    CurrencyInfo('EUR', 'Euro', '€', 2),
    CurrencyInfo('GBP', 'British Pound', '£', 2),
    CurrencyInfo('AED', 'UAE Dirham', 'AED', 2),
    CurrencyInfo('SAR', 'Saudi Riyal', 'SAR', 2),
    CurrencyInfo('INR', 'Indian Rupee', '₹', 2),
    CurrencyInfo('BDT', 'Bangladeshi Taka', 'Tk', 2),
    CurrencyInfo('CAD', 'Canadian Dollar', r'CA$', 2),
    CurrencyInfo('AUD', 'Australian Dollar', r'A$', 2),
    CurrencyInfo('SGD', 'Singapore Dollar', r'S$', 2),
    CurrencyInfo('MYR', 'Malaysian Ringgit', 'RM', 2),
    CurrencyInfo('TRY', 'Turkish Lira', '₺', 2),
    CurrencyInfo('CNY', 'Chinese Yuan', 'CN¥', 2),
    CurrencyInfo('JPY', 'Japanese Yen', '¥', 0),
    CurrencyInfo('KWD', 'Kuwaiti Dinar', 'KWD', 3),
    CurrencyInfo('QAR', 'Qatari Riyal', 'QAR', 2),
    CurrencyInfo('CHF', 'Swiss Franc', 'CHF', 2),
  ];

  static final Map<String, CurrencyInfo> _byCode = {
    for (final c in all) c.code: c,
  };

  static bool isSupported(String code) => _byCode.containsKey(code);

  /// Unknown ISO codes are still representable (2 digits, code as symbol).
  static CurrencyInfo of(String code) =>
      _byCode[code] ?? CurrencyInfo(code, code, code, 2);
}
