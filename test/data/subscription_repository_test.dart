import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onevault/core/errors/app_exception.dart';
import 'package:onevault/features/subscriptions/data/subscription_repository.dart';
import 'package:onevault/features/subscriptions/domain/subscription.dart';
import 'package:onevault/features/subscriptions/domain/subscription_event.dart';

import '../domain/billing_test.dart' show sub;

void main() {
  late FakeFirebaseFirestore db;
  late SubscriptionRepository repo;
  const uid = 'u1';

  setUp(() {
    db = FakeFirebaseFirestore();
    repo = SubscriptionRepository(db);
  });

  Future<List<EventType>> eventTypes(String id) async =>
      (await repo.loadEvents(uid, id)).map((e) => e.type).toList();

  test(
    'create stores integer minor units, original currency and a created event',
    () async {
      final (id, _) = await repo.create(
        uid,
        sub(id: '', amount: 999, currency: 'USD'),
      );
      final doc = (await db.doc('users/$uid/subscriptions/$id').get()).data()!;
      expect(doc['amountMinor'], 999);
      expect(doc['amountMinor'], isA<int>());
      expect(doc['currency'], 'USD');
      expect(doc['pendingDeletion'], false);
      expect(await eventTypes(id), [EventType.created]);
      final list = await repo.watchAll(uid).first;
      expect(list.single.id, id);
    },
  );

  test('invalid records are rejected before writing', () async {
    expect(
      () => repo.create(uid, sub(id: '', status: SubscriptionStatus.trial)),
      throwsA(isA<AppException>()),
    );
    expect(
      (await db.collection('users/$uid/subscriptions').get()).docs,
      isEmpty,
    );
  });

  test('update appends events only for meaningful changes', () async {
    final (id, _) = await repo.create(uid, sub(id: ''));
    final s = (await repo.watchAll(uid).first).single;
    expect(await repo.update(uid, s, s.copyWith()), isNull);
    await repo.update(uid, s, s.copyWith(amountMinor: 120000));
    final s2 = (await repo.watchAll(uid).first).single;
    await repo.update(uid, s2, s2.copyWith(status: SubscriptionStatus.paused));
    final types = await eventTypes(id);
    expect(
      types,
      containsAll([
        EventType.created,
        EventType.priceChanged,
        EventType.paused,
      ]),
    );
    expect(types, hasLength(3));
    final price = (await repo.loadEvents(
      uid,
      id,
    )).firstWhere((e) => e.type == EventType.priceChanged);
    expect(price.previousAmountMinor, 100000);
    expect(price.amountMinor, 120000);
  });

  test('source cannot be changed by an edit', () async {
    final (id, _) = await repo.create(
      uid,
      sub(id: '').copyWith(source: SubscriptionSource.gmail),
    );
    final s = (await repo.watchAll(uid).first).single;
    await repo.update(
      uid,
      s,
      s.copyWith(source: SubscriptionSource.manual, plan: 'x'),
    );
    final doc = (await db.doc('users/$uid/subscriptions/$id').get()).data()!;
    expect(doc['source'], 'gmail');
  });

  test('delete removes the record and its history', () async {
    final (id, _) = await repo.create(uid, sub(id: ''));
    final s = (await repo.watchAll(uid).first).single;
    await repo.update(uid, s, s.copyWith(amountMinor: 1));
    await repo.delete(uid, id);
    expect(
      (await db.doc('users/$uid/subscriptions/$id').get()).exists,
      isFalse,
    );
    expect(
      (await db.collection('users/$uid/subscriptions/$id/events').get()).docs,
      isEmpty,
    );
  });

  test('a record left frozen by an interrupted delete is hidden and completed later', () async {
    final (id, _) = await repo.create(uid, sub(id: ''));
    await db.doc('users/$uid/subscriptions/$id').update({
      'pendingDeletion': true,
    });
    expect(await repo.watchAll(uid).first, isEmpty);
    expect(await repo.deleteAll(uid), 1);
    expect(
      (await db.collection('users/$uid/subscriptions').get()).docs,
      isEmpty,
    );
    expect(
      (await db.collection('users/$uid/subscriptions/$id/events').get()).docs,
      isEmpty,
    );
  });
}
