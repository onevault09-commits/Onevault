// Account isolation of the real on-device Firestore cache. Run on an
// Android emulator with the Firebase emulators:
//   flutter test integration_test/session_cache_test.dart \
//     --dart-define=USE_FIREBASE_EMULATORS=true
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:onevault/bootstrap.dart';
import 'package:onevault/core/errors/app_exception.dart';
import 'package:onevault/core/utils/local_date.dart';
import 'package:onevault/features/authentication/application/auth_actions.dart';
import 'package:onevault/features/authentication/application/auth_providers.dart';
import 'package:onevault/features/settings/data/profile_repository.dart';
import 'package:onevault/features/subscriptions/data/subscription_repository.dart';
import 'package:onevault/features/subscriptions/domain/subscription.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import 'emulator_support.dart';

Subscription sub(String name) => Subscription(
  id: '',
  serviceName: name,
  amountMinor: 50000,
  currency: 'PKR',
  interval: BillingInterval.monthly,
  startDate: LocalDate(2026, 9, 1),
  firstBillingDate: LocalDate(2026, 9, 1),
  category: SubscriptionCategory.other,
  status: SubscriptionStatus.active,
);

/// Whether the document is readable from the local cache only.
Future<bool> inLocalCache(DocumentReference<Map<String, dynamic>> ref) async {
  try {
    final snap = await ref.get(const GetOptions(source: Source.cache));
    return snap.exists;
  } on FirebaseException {
    return false; // not in cache
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late List<Override> overrides;
  late ProviderContainer container;
  // Assigned after bootstrap() initialises Firebase in setUpAll.
  late FirebaseFirestore db;

  Future<String> createVerified(String email) async {
    final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
      email: email,
      password: 'goodpass1',
    );
    await cred.user!.sendEmailVerification();
    await AuthEmulator.verifyEmail(email);
    await FirebaseAuth.instance.currentUser!.reload();
    await FirebaseAuth.instance.currentUser!.getIdToken(true);
    await ProfileRepository(db)
        .ensureProfile(FirebaseAuth.instance.currentUser!);
    return FirebaseAuth.instance.currentUser!.uid;
  }

  Future<String> signIn(String email) async {
    await FirebaseAuth.instance.signInWithEmailAndPassword(
      email: email,
      password: 'goodpass1',
    );
    await FirebaseAuth.instance.currentUser!.getIdToken(true);
    return FirebaseAuth.instance.currentUser!.uid;
  }

  /// Waits until the app's session state has caught up with Firebase Auth.
  Future<void> sessionIs(String? uid) async {
    for (var i = 0; i < 50; i++) {
      if (container.read(currentUidProvider) == uid) return;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    fail('session never became $uid');
  }

  setUpAll(() async {
    overrides = await bootstrap();
    db = FirebaseFirestore.instance;
    await FirebaseAuth.instance.signOut();
    await AuthEmulator.clearAccounts();
    await FirestoreEmulator.clear();
  });

  setUp(() {
    container = ProviderContainer(overrides: overrides);
    container.listen(authUserProvider, (_, _) {});
    container.listen(currentUidProvider, (_, _) {});
  });

  tearDown(() => container.dispose());

  testWidgets(
    'sign-out removes the account\'s documents from the device cache',
    (_) async {
      final alice = await createVerified('alice.cache@example.com');
      await sessionIs(alice);
      final repo = SubscriptionRepository(db);
      final (id, result) = await repo.create(alice, sub('Alice Music'));
      expect(result, WriteResult.synced);
      final ref = db.doc('users/$alice/subscriptions/$id');
      expect(await inLocalCache(ref), isTrue, reason: 'precondition: cached');

      await container.read(authActionsProvider).signOut();
      await sessionIs(null);

      // Real SQLite cache no longer holds Alice's records.
      expect(await inLocalCache(ref), isFalse);
      expect(await inLocalCache(db.doc('users/$alice')), isFalse);

      // Firestore keeps working for the next account, under the real rules.
      final bob = await createVerified('bob.cache@example.com');
      await sessionIs(bob);
      final (bobId, bobResult) = await SubscriptionRepository(db)
          .create(bob, sub('Bob Cloud'));
      expect(bobResult, WriteResult.synced);
      final server = await db
          .doc('users/$bob/subscriptions/$bobId')
          .get(const GetOptions(source: Source.server));
      expect(server.data()!['serviceName'], 'Bob Cloud');
      // Bob cannot read Alice's data from the server either.
      await expectLater(
        db
            .doc('users/$alice/subscriptions/$id')
            .get(const GetOptions(source: Source.server)),
        throwsA(
          isA<FirebaseException>().having(
            (e) => e.code,
            'code',
            'permission-denied',
          ),
        ),
      );
      await container.read(authActionsProvider).signOut();
      await sessionIs(null);
    },
  );

  testWidgets(
    'unsynced offline writes: refused without consent, never synced for another user',
    (_) async {
      final alice = await signIn('alice.cache@example.com');
      await sessionIs(alice);
      await db.disableNetwork();
      final (offlineId, result) = await SubscriptionRepository(db)
          .create(alice, sub('Offline Only'));
      expect(result, WriteResult.queuedOffline);
      final offlineRef = db.doc('users/$alice/subscriptions/$offlineId');
      expect(await inLocalCache(offlineRef), isTrue);

      // Without consent sign-out is refused and nothing changes.
      await expectLater(
        container.read(authActionsProvider).signOut(),
        throwsA(
          isA<AppException>().having(
            (e) => e.code,
            'code',
            AppErrorCode.unsyncedChanges,
          ),
        ),
      );
      expect(FirebaseAuth.instance.currentUser?.uid, alice);
      expect(await inLocalCache(offlineRef), isTrue);

      // With explicit consent the queued write is discarded with the cache.
      await container.read(authActionsProvider).signOut(discardUnsynced: true);
      await sessionIs(null);
      expect(await inLocalCache(offlineRef), isFalse);

      // Bob signs in online; Alice's discarded write must not reach the server
      // under Bob's account (or at all).
      final bob = await signIn('bob.cache@example.com');
      await sessionIs(bob);
      await db.enableNetwork();
      await Future<void>.delayed(const Duration(seconds: 3));
      final bobSubs = await db
          .collection('users/$bob/subscriptions')
          .get(const GetOptions(source: Source.server));
      expect(
        bobSubs.docs.map((d) => d.data()['serviceName']),
        isNot(contains('Offline Only')),
      );
      await container.read(authActionsProvider).signOut();
      await sessionIs(null);

      // Alice herself does not find it on the server either: it was discarded.
      final aliceAgain = await signIn('alice.cache@example.com');
      await sessionIs(aliceAgain);
      final aliceServer = await db
          .doc('users/$alice/subscriptions/$offlineId')
          .get(const GetOptions(source: Source.server));
      expect(aliceServer.exists, isFalse);
      await container.read(authActionsProvider).signOut();
    },
  );
}
