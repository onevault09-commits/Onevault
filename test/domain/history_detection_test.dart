import 'package:flutter_test/flutter_test.dart';
import 'package:onevault/core/utils/local_date.dart';
import 'package:onevault/features/subscriptions/domain/detection.dart';
import 'package:onevault/features/subscriptions/domain/service_catalog.dart';
import 'package:onevault/features/subscriptions/domain/subscription.dart';
import 'package:onevault/features/subscriptions/domain/subscription_event.dart';

import 'billing_test.dart' show sub;

void main() {
  group('diffEvents', () {
    test('unchanged save creates no events', () {
      final s = sub();
      expect(diffEvents(s, s.copyWith()), isEmpty);
    });

    test('price change records old and new amounts', () {
      final e = diffEvents(sub(amount: 110000), sub(amount: 120000));
      expect(e.single.type, EventType.priceChanged);
      expect(e.single.previousAmountMinor, 110000);
      expect(e.single.amountMinor, 120000);
    });

    test('status transitions map to explicit events', () {
      EventType t(SubscriptionStatus a, SubscriptionStatus b) => diffEvents(
        sub(status: a, trialEnd: '2026-03-01'),
        sub(status: b, trialEnd: '2026-03-01'),
      ).single.type;
      expect(
        t(SubscriptionStatus.active, SubscriptionStatus.paused),
        EventType.paused,
      );
      expect(
        t(SubscriptionStatus.paused, SubscriptionStatus.active),
        EventType.resumed,
      );
      expect(
        t(SubscriptionStatus.active, SubscriptionStatus.cancelled),
        EventType.cancelled,
      );
      expect(
        t(SubscriptionStatus.cancelled, SubscriptionStatus.active),
        EventType.reactivated,
      );
      expect(
        t(SubscriptionStatus.trial, SubscriptionStatus.active),
        EventType.trialConverted,
      );
    });

    test('archive and detail edits', () {
      final types = diffEvents(
        sub(),
        sub(archived: true).copyWith(plan: 'Premium'),
      ).map((e) => e.type).toList();
      expect(types, [EventType.archived, EventType.updated]);
    });

    test('creation event reflects the source', () {
      expect(creationEvent(sub()).type, EventType.created);
      expect(
        creationEvent(sub().copyWith(source: SubscriptionSource.gmail)).type,
        EventType.imported,
      );
    });
  });

  group('duplicates', () {
    test('same service, plan and price is an exact duplicate', () {
      final existing = sub(id: 'a')
          .copyWith(serviceName: 'Netflix', plan: 'Standard');
      final candidate = sub(id: '')
          .copyWith(serviceName: 'NETFLIX', plan: 'standard');
      final m = findPossibleDuplicates(candidate, [existing]);
      expect(m.single.strength, DuplicateStrength.exact);
    });

    test('same service with a different price is likely', () {
      final existing = sub(id: 'a').copyWith(serviceName: 'Spotify Premium');
      final candidate = sub(id: '', amount: 1).copyWith(serviceName: 'Spotify');
      expect(
        findPossibleDuplicates(candidate, [existing]).single.strength,
        DuplicateStrength.likely,
      );
    });

    test('ignores cancelled, archived, itself and unrelated services', () {
      final a = sub(
        id: 'a',
        status: SubscriptionStatus.cancelled,
      ).copyWith(serviceName: 'Netflix');
      final b = sub(id: 'b', archived: true).copyWith(serviceName: 'Netflix');
      final c = sub(id: 'c').copyWith(serviceName: 'Notion');
      final self = sub(id: 'x').copyWith(serviceName: 'Netflix');
      expect(findPossibleDuplicates(self, [a, b, c, self]), isEmpty);
    });

    test('same import reference is exact', () {
      final existing = sub(id: 'a')
          .copyWith(serviceName: 'A', sourceRef: () => 'gmail:1');
      final candidate = sub(id: '')
          .copyWith(serviceName: 'B', sourceRef: () => 'gmail:1');
      expect(
        findPossibleDuplicates(candidate, [existing]).single.strength,
        DuplicateStrength.exact,
      );
    });
  });

  group('price changes', () {
    test('percent change uses integer maths', () {
      const p = PriceChange(
        previousMinor: 110000,
        newMinor: 123200,
        currency: 'PKR',
      );
      expect(p.changePermille, 120);
      expect(p.isIncrease, isTrue);
      const q = PriceChange(previousMinor: 300, newMinor: 200, currency: 'PKR');
      expect(q.changePermille, -333);
    });

    test('recent price change window', () {
      final events = [
        SubscriptionEvent(
          type: EventType.priceChanged,
          amountMinor: 2,
          previousAmountMinor: 1,
          currency: 'PKR',
          at: DateTime(2026, 9, 1),
        ),
      ];
      expect(recentPriceChange(events, LocalDate(2026, 9, 10)), isNotNull);
      expect(recentPriceChange(events, LocalDate(2026, 12, 10)), isNull);
    });

    test('observed price differences', () {
      final s = sub(amount: 100);
      expect(observedPriceChange(s, 100, 'PKR'), isNull);
      expect(observedPriceChange(s, 120, 'USD'), isNull);
      expect(observedPriceChange(s, 120, 'PKR')!.newMinor, 120);
    });
  });

  group('catalogue', () {
    test('matches merchants and aliases', () {
      expect(matchCatalog('NETFLIX.COM receipt')?.id, 'netflix');
      expect(
        matchCatalog('Your Microsoft 365 Family renewal')?.id,
        'microsoft-365',
      );
      expect(matchCatalog('Adobe Systems')?.id, 'adobe-creative-cloud');
      expect(matchCatalog('Unknown Local Gym'), isNull);
    });

    test('curated links are https only', () {
      for (final s in serviceCatalog) {
        expect(s.website.startsWith('https://'), isTrue, reason: s.id);
        if (s.manageUrl != null) {
          expect(s.manageUrl!.startsWith('https://'), isTrue, reason: s.id);
        }
      }
    });
  });
}
