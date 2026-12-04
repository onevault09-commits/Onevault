import 'package:flutter_test/flutter_test.dart';
import 'package:onevault/core/utils/local_date.dart';
import 'package:onevault/core/utils/money.dart';
import 'package:onevault/features/subscriptions/domain/billing.dart';
import 'package:onevault/features/subscriptions/domain/subscription.dart';

LocalDate d(String s) => LocalDate.tryParse(s)!;

Subscription sub({
  String id = 's',
  int amount = 100000,
  String currency = 'PKR',
  BillingInterval interval = BillingInterval.monthly,
  String start = '2026-01-31',
  String? first,
  SubscriptionStatus status = SubscriptionStatus.active,
  String? trialEnd,
  String? cancelledOn,
  String? pausedOn,
  bool archived = false,
}) => Subscription(
  id: id,
  serviceName: 'Svc $id',
  amountMinor: amount,
  currency: currency,
  interval: interval,
  startDate: d(start),
  firstBillingDate: d(first ?? start),
  trialEndDate: trialEnd == null ? null : d(trialEnd),
  category: SubscriptionCategory.other,
  status: status,
  cancelledOn: cancelledOn == null ? null : d(cancelledOn),
  pausedOn: pausedOn == null ? null : d(pausedOn),
  archived: archived,
);

void main() {
  group('LocalDate', () {
    test('parses only valid dates', () {
      expect(LocalDate.tryParse('2026-02-29'), isNull);
      expect(LocalDate.tryParse('2028-02-29'), isNotNull);
      expect(LocalDate.tryParse('2026-13-01'), isNull);
      expect(LocalDate.tryParse('26-01-01'), isNull);
      expect(LocalDate.tryParse('2026-04-31'), isNull);
    });

    test('leap years', () {
      expect(LocalDate.isLeapYear(2024), isTrue);
      expect(LocalDate.isLeapYear(2026), isFalse);
      expect(LocalDate.isLeapYear(1900), isFalse);
      expect(LocalDate.isLeapYear(2000), isTrue);
    });

    test('addDays crosses months and years', () {
      expect(d('2026-12-31').addDays(1), d('2027-01-01'));
      expect(d('2028-02-28').addDays(1), d('2028-02-29'));
      expect(d('2026-03-01').addDays(-1), d('2026-02-28'));
    });
  });

  group('renewal dates', () {
    test('month-end anchor clamps and recovers', () {
      final a = d('2026-01-31');
      expect(
        Billing.occurrence(a, BillingInterval.monthly, 1),
        d('2026-02-28'),
      );
      expect(
        Billing.occurrence(a, BillingInterval.monthly, 2),
        d('2026-03-31'),
      );
      expect(
        Billing.occurrence(a, BillingInterval.monthly, 3),
        d('2026-04-30'),
      );
      expect(
        Billing.occurrence(a, BillingInterval.monthly, 13),
        d('2027-02-28'),
      );
    });

    test('February in a leap year', () {
      final a = d('2028-01-30');
      expect(
        Billing.occurrence(a, BillingInterval.monthly, 1),
        d('2028-02-29'),
      );
      expect(
        Billing.occurrence(d('2027-01-31'), BillingInterval.monthly, 1),
        d('2027-02-28'),
      );
    });

    test('yearly from Feb 29', () {
      final a = d('2028-02-29');
      expect(Billing.occurrence(a, BillingInterval.yearly, 1), d('2029-02-28'));
      expect(Billing.occurrence(a, BillingInterval.yearly, 4), d('2032-02-29'));
    });

    test('quarterly and half-yearly', () {
      final a = d('2026-08-31');
      expect(
        Billing.occurrence(a, BillingInterval.quarterly, 1),
        d('2026-11-30'),
      );
      expect(
        Billing.occurrence(a, BillingInterval.quarterly, 2),
        d('2027-02-28'),
      );
      expect(
        Billing.occurrence(a, BillingInterval.halfYearly, 1),
        d('2027-02-28'),
      );
      expect(
        Billing.occurrence(a, BillingInterval.halfYearly, 2),
        d('2027-08-31'),
      );
    });

    test('weekly', () {
      final a = d('2026-12-28');
      expect(Billing.occurrence(a, BillingInterval.weekly, 1), d('2027-01-04'));
      expect(
        Billing.nextOnOrAfter(a, BillingInterval.weekly, d('2027-01-05')),
        d('2027-01-11'),
      );
    });

    test('nextOnOrAfter', () {
      final a = d('2026-01-31');
      expect(
        Billing.nextOnOrAfter(a, BillingInterval.monthly, d('2025-12-01')),
        a,
      );
      expect(Billing.nextOnOrAfter(a, BillingInterval.monthly, a), a);
      expect(
        Billing.nextOnOrAfter(a, BillingInterval.monthly, d('2026-02-01')),
        d('2026-02-28'),
      );
      expect(
        Billing.nextOnOrAfter(a, BillingInterval.monthly, d('2026-02-28')),
        d('2026-02-28'),
      );
      expect(
        Billing.nextOnOrAfter(a, BillingInterval.monthly, d('2026-03-01')),
        d('2026-03-31'),
      );
      expect(
        Billing.nextOnOrAfter(a, BillingInterval.yearly, d('2026-02-01')),
        d('2027-01-31'),
      );
    });

    test('occurrencesBetween is exhaustive and ordered', () {
      final list = Billing.occurrencesBetween(
        d('2026-01-31'),
        BillingInterval.monthly,
        d('2026-01-01'),
        d('2026-12-31'),
      );
      expect(list.length, 12);
      expect(list[1], d('2026-02-28'));
      expect(list.last, d('2026-12-31'));
    });
  });

  group('statuses and trials', () {
    final today = d('2026-09-10');

    test('active charges next on the cycle', () {
      expect(
        Billing.nextCharge(sub(start: '2026-01-15'), today),
        d('2026-09-15'),
      );
      expect(Billing.daysLeft(sub(start: '2026-01-15'), today), 5);
    });

    test('paused, cancelled and archived do not charge', () {
      expect(
        Billing.nextCharge(sub(status: SubscriptionStatus.paused), today),
        isNull,
      );
      expect(
        Billing.nextCharge(sub(status: SubscriptionStatus.cancelled), today),
        isNull,
      );
      expect(Billing.nextCharge(sub(archived: true), today), isNull);
    });

    test('a trial first charges at its first billing date', () {
      final t = sub(
        start: '2026-09-01',
        first: '2026-09-15',
        status: SubscriptionStatus.trial,
        trialEnd: '2026-09-15',
      );
      expect(Billing.nextCharge(t, today), d('2026-09-15'));
      expect(Billing.trialNeedsReview(t, today), isFalse);
      expect(Billing.trialNeedsReview(t, d('2026-09-16')), isTrue);
    });

    test('charges stop at cancellation and pause dates', () {
      final c = sub(
        start: '2026-01-10',
        status: SubscriptionStatus.cancelled,
        cancelledOn: '2026-05-01',
      );
      expect(Billing.chargesInMonth(c, const YearMonth(2026, 4)), [
        d('2026-04-10'),
      ]);
      expect(Billing.chargesInMonth(c, const YearMonth(2026, 5)), isEmpty);
      final p = sub(
        start: '2026-01-10',
        status: SubscriptionStatus.paused,
        pausedOn: '2026-03-10',
      );
      expect(Billing.chargesInMonth(p, const YearMonth(2026, 3)), isEmpty);
      expect(Billing.chargesInMonth(p, const YearMonth(2026, 2)), hasLength(1));
    });

    test('no charges before the first billing date', () {
      final s = sub(start: '2026-06-20');
      expect(Billing.chargesInMonth(s, const YearMonth(2026, 5)), isEmpty);
      expect(Billing.chargesInMonth(s, const YearMonth(2026, 6)), [
        d('2026-06-20'),
      ]);
    });
  });

  group('money totals', () {
    test('monthly equivalents use integer rounding', () {
      expect(Billing.monthlyEquivalentMinor(1200, BillingInterval.yearly), 100);
      expect(
        Billing.monthlyEquivalentMinor(1000, BillingInterval.quarterly),
        333,
      );
      expect(
        Billing.monthlyEquivalentMinor(500, BillingInterval.quarterly),
        167,
      );
      expect(
        Billing.monthlyEquivalentMinor(1000, BillingInterval.weekly),
        4333,
      );
      expect(Billing.monthlyEquivalentMinor(999, BillingInterval.monthly), 999);
      expect(
        Billing.yearlyEquivalentMinor(999, BillingInterval.monthly),
        11988,
      );
    });

    test(
      'run rate is per currency, excludes trials, paused, cancelled, archived',
      () {
        final totals = Billing.monthlyRunRate([
          sub(id: 'a', amount: 110000),
          sub(id: 'b', amount: 34900),
          sub(id: 'c', amount: 999, currency: 'USD'),
          sub(
            id: 'd',
            amount: 12000,
            currency: 'USD',
            interval: BillingInterval.yearly,
          ),
          sub(
            id: 'e',
            amount: 50000,
            status: SubscriptionStatus.trial,
            trialEnd: '2026-10-01',
          ),
          sub(id: 'f', amount: 50000, status: SubscriptionStatus.paused),
          sub(id: 'g', amount: 50000, status: SubscriptionStatus.cancelled),
          sub(id: 'h', amount: 50000, archived: true),
        ]);
        expect(totals.keys.toSet(), {'PKR', 'USD'});
        expect(totals['PKR'], const Money(144900, 'PKR'));
        expect(totals['USD'], const Money(1999, 'USD'));
      },
    );

    test('billed in month counts each charge once per currency', () {
      final billed = Billing.billedInMonth([
        sub(
          id: 'a',
          amount: 1000,
          interval: BillingInterval.weekly,
          start: '2026-09-01',
        ),
        sub(id: 'b', amount: 5000, currency: 'USD', start: '2026-01-05'),
      ], const YearMonth(2026, 9));
      expect(billed['PKR'], const Money(5000, 'PKR')); // Sep 1, 8, 15, 22, 29
      expect(billed['USD'], const Money(5000, 'USD'));
    });
  });

  group('validation', () {
    test('trial needs an end date and sane dates', () {
      expect(sub(status: SubscriptionStatus.trial).validate(), isNotEmpty);
      expect(
        sub(start: '2026-05-01', first: '2026-04-01').validate(),
        isNotEmpty,
      );
      expect(sub().validate(), isEmpty);
      expect(sub(amount: -1).validate(), isNotEmpty);
    });

    test('firestore round trip', () {
      final s = sub(status: SubscriptionStatus.trial, trialEnd: '2026-02-14');
      final back = Subscription.fromFirestore('s', s.toFirestore())!;
      expect(back.trialEndDate, d('2026-02-14'));
      expect(back.status, SubscriptionStatus.trial);
      expect(back.amountMinor, s.amountMinor);
      expect(back.firstBillingDate, s.firstBillingDate);
    });

    test('malformed documents are skipped, not crashing', () {
      expect(Subscription.fromFirestore('x', {'serviceName': 'A'}), isNull);
      expect(
        Subscription.fromFirestore('x', {
          ...sub().toFirestore(),
          'amountMinor': 1.5,
        }),
        isNull,
      );
      expect(
        Subscription.fromFirestore('x', {
          ...sub().toFirestore(),
          'pendingDeletion': true,
        }),
        isNull,
      );
    });
  });
}
