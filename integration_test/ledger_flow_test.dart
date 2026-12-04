// Ledger integration test against the Firebase emulators with the real
// security rules:
//   flutter test integration_test/ledger_flow_test.dart \
//     --dart-define=USE_FIREBASE_EMULATORS=true
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:onevault/bootstrap.dart';
import 'package:onevault/core/utils/local_date.dart';
import 'package:onevault/features/settings/data/profile_repository.dart';
import 'package:onevault/features/subscriptions/data/subscription_repository.dart';
import 'package:onevault/features/subscriptions/domain/subscription.dart';
import 'package:onevault/features/subscriptions/domain/subscription_event.dart';

import 'emulator_support.dart';

Subscription netflix() => Subscription(
  id: '',
  serviceName: 'Netflix',
  serviceId: 'netflix',
  plan: 'Standard',
  amountMinor: 110000,
  currency: 'PKR',
  interval: BillingInterval.monthly,
  startDate: LocalDate(2026, 1, 31),
  firstBillingDate: LocalDate(2026, 1, 31),
  category: SubscriptionCategory.streaming,
  status: SubscriptionStatus.active,
);

Future<void> expectPermissionDenied(Future<Object?> future) async {
  try {
    await future;
  } on FirebaseException catch (e) {
    expect(e.code, 'permission-denied', reason: '${e.code}: ${e.message}');
    return;
  }
  fail('Expected permission-denied, but the request succeeded.');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late FirebaseFirestore db;
  late SubscriptionRepository repo;
  late String uid;

  setUpAll(() async {
    await bootstrap();
    await FirebaseAuth.instance.signOut();
    await AuthEmulator.clearAccounts();
    await FirestoreEmulator.clear();
    db = FirebaseFirestore.instance;
    repo = SubscriptionRepository(db);
    const email = 'ledger.user@example.com';
    final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
      email: email,
      password: 'goodpass1',
    );
    await cred.user!.sendEmailVerification();
    await AuthEmulator.verifyEmail(email);
    await cred.user!.reload();
    await FirebaseAuth.instance.currentUser!.getIdToken(true);
    uid = FirebaseAuth.instance.currentUser!.uid;
    expect(FirebaseAuth.instance.currentUser!.emailVerified, isTrue);
    await ProfileRepository(db)
        .ensureProfile(FirebaseAuth.instance.currentUser!);
  });

  testWidgets('create, price change history, status, delete under real rules', (
    _,
  ) async {
    final (id, result) = await repo.create(uid, netflix());
    expect(result, WriteResult.synced);
    final doc = await db.doc('users/$uid/subscriptions/$id').get();
    expect(doc.data()!['amountMinor'], 110000);
    expect(doc.data()!['createdAt'], isA<Timestamp>());

    final s = (await repo.watchAll(uid).first).single;
    expect(
      await repo.update(uid, s, s.copyWith(amountMinor: 125000)),
      WriteResult.synced,
    );
    final s2 = (await repo.watchAll(uid).first).single;
    expect(s2.amountMinor, 125000);
    await repo.update(
      uid,
      s2,
      s2.copyWith(
        status: SubscriptionStatus.cancelled,
        cancelledOn: () => LocalDate(2026, 9, 10),
      ),
    );

    final events = await repo.loadEvents(uid, id);
    expect(events.map((e) => e.type).toSet(), {
      EventType.created,
      EventType.priceChanged,
      EventType.cancelled,
    });
    final price = events.firstWhere((e) => e.type == EventType.priceChanged);
    expect(price.previousAmountMinor, 110000);
    expect(price.amountMinor, 125000);

    // History is append-only: edits and deletes of events are denied.
    final eventRef = db.doc(
      'users/$uid/subscriptions/$id/events/${events.first.id}',
    );
    await expectPermissionDenied(eventRef.update({'amountMinor': 1}));
    await expectPermissionDenied(eventRef.delete());

    // Invalid data is rejected by the rules even if the client is bypassed.
    await expectPermissionDenied(
      db.doc('users/$uid/subscriptions/$id').update({
        'amountMinor': 1.5,
        'updatedAt': FieldValue.serverTimestamp(),
      }),
    );
    await expectPermissionDenied(
      db.doc('users/$uid/subscriptions/$id').update({
        'password': 'x',
        'updatedAt': FieldValue.serverTimestamp(),
      }),
    );

    // Cross-user access is denied.
    await seedDocumentAsAdmin('users/intruder-target/subscriptions/s1', {
      'serviceName': 'X',
    });
    await expectPermissionDenied(
      db.doc('users/intruder-target/subscriptions/s1').get(),
    );
    await expectPermissionDenied(
      db.collection('users/intruder-target/subscriptions').get(),
    );

    // Safe deletion removes the record and its history.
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

  testWidgets('offline writes are queued and sync when back online', (_) async {
    await db.disableNetwork();
    final (id, result) = await repo.create(
      uid,
      netflix().copyWith(serviceName: 'Spotify', serviceId: () => 'spotify'),
    );
    expect(result, WriteResult.queuedOffline);
    // Visible locally while offline.
    final local = await repo.watchAll(uid).first;
    expect(local.map((s) => s.id), contains(id));

    await db.enableNetwork();
    await db.waitForPendingWrites();
    final server = await db
        .doc('users/$uid/subscriptions/$id')
        .get(const GetOptions(source: Source.server));
    expect(server.exists, isTrue);
    expect(server.data()!['serviceName'], 'Spotify');
    final events = await db
        .collection('users/$uid/subscriptions/$id/events')
        .get(const GetOptions(source: Source.server));
    expect(events.docs.single.data()['type'], 'created');
  });
}
