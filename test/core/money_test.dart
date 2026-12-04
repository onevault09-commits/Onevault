import 'package:flutter_test/flutter_test.dart';
import 'package:onevault/core/utils/money.dart';

void main() {
  group('Money.parseMinor', () {
    test('parses whole and fractional amounts into minor units', () {
      expect(Money.parseMinor('1100', 'PKR'), 110000);
      expect(Money.parseMinor('1,100.50', 'PKR'), 110050);
      expect(Money.parseMinor('0.5', 'USD'), 50);
      expect(Money.parseMinor('9.99', 'USD'), 999);
      expect(Money.parseMinor(' 349 ', 'PKR'), 34900);
    });

    test('respects currency minor digits', () {
      expect(Money.parseMinor('1500', 'JPY'), 1500);
      expect(Money.parseMinor('1500.5', 'JPY'), isNull);
      expect(Money.parseMinor('1.234', 'KWD'), 1234);
      expect(Money.parseMinor('1.234', 'USD'), isNull);
    });

    test('rejects invalid input', () {
      for (final s in ['', 'abc', '-5', '1.2.3', '1e5', '12abc']) {
        expect(Money.parseMinor(s, 'PKR'), isNull, reason: s);
      }
    });

    test('avoids floating point drift', () {
      // 0.1 + 0.2 style problems cannot occur with integer minor units.
      final a = Money(Money.parseMinor('0.10', 'USD')!, 'USD');
      final b = Money(Money.parseMinor('0.20', 'USD')!, 'USD');
      expect((a + b).minor, 30);
    });
  });

  group('Money arithmetic', () {
    test('refuses to combine different currencies', () {
      expect(
        () => const Money(100, 'PKR') + const Money(100, 'USD'),
        throwsArgumentError,
      );
    });

    test('toInput round-trips', () {
      expect(Money.toInput(110050, 'PKR'), '1100.50');
      expect(Money.toInput(110000, 'PKR'), '1100');
      expect(Money.toInput(1500, 'JPY'), '1500');
      expect(Money.parseMinor(Money.toInput(123456, 'USD'), 'USD'), 123456);
    });
  });

  group('format', () {
    test('formats with symbols and grouping', () {
      expect(format(const Money(284900, 'PKR')), 'Rs 2,849');
      expect(
        format(const Money(110000, 'PKR'), forceDecimals: true),
        'Rs 1,100.00',
      );
      expect(format(const Money(999, 'USD')), r'$ 9.99');
      expect(format(const Money(1500, 'JPY')), '¥ 1,500');
      expect(format(const Money(1234, 'XYZ')), 'XYZ 12.34');
    });
  });
}
