// Real-Firestore checks for the Galaxy A16 bugs (emulators, real rules):
//   flutter test integration_test/device_bugs_test.dart \
//     --dart-define=USE_FIREBASE_EMULATORS=true
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:onevault/bootstrap.dart';
import 'package:onevault/core/errors/app_exception.dart';
import 'package:onevault/features/settings/data/profile_repository.dart';
import 'package:onevault/features/settings/domain/user_profile.dart';
import 'package:onevault/features/subscriptions/data/subscription_repository.dart';

import 'emulator_support.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late FirebaseFirestore db;

  Future<String> createVerified(String email, {bool profile = true}) async {
    await FirebaseAuth.instance.signOut();
    final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
      email: email,
      password: 'goodpass1',
    );
    await cred.user!.sendEmailVerification();
    await AuthEmulator.verifyEmail(email);
    await FirebaseAuth.instance.currentUser!.reload();
    await FirebaseAuth.instance.currentUser!.getIdToken(true);
    if (profile) {
      await ProfileRepository(db)
          .ensureProfile(FirebaseAuth.instance.currentUser!);
    }
    return FirebaseAuth.instance.currentUser!.uid;
  }

  setUpAll(() async {
    await bootstrap();
    db = FirebaseFirestore.instance;
    await FirebaseAuth.instance.signOut();
    await AuthEmulator.clearAccounts();
    await FirestoreEmulator.clear();
  });

  testWidgets('Bug 5: a rejected "onboarding complete" never reaches the app', (
    _,
  ) async {
    final uid = await createVerified('rejected@example.com');
    final repo = ProfileRepository(db);
    final seen = <bool>[];
    final sub = repo.watch(uid).listen((p) {
      if (p != null) seen.add(p.onboardingCompleted);
    });
    // Control: the raw document does show the optimistic local value, so
    // this test really exercises a write that is applied and rolled back.
    final raw = <bool>[];
    final rawSub = db
        .doc('users/$uid')
        .snapshots(includeMetadataChanges: true)
        .listen((s) => raw.add(s.data()?['onboardingCompleted'] == true));
    await Future<void>.delayed(const Duration(seconds: 1));
    // Rejected by the rules (invalid currency), like the device's live
    // rules rejected every profile update.
    Object? error;
    try {
      await db.doc('users/$uid').update({
        'onboardingCompleted': true,
        'currencyPreference': 'not-a-currency',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      error = e;
    }
    await Future<void>.delayed(const Duration(seconds: 1));
    await sub.cancel();
    await rawSub.cancel();
    expect((error as FirebaseException?)?.code, 'permission-denied');
    expect(raw, contains(true), reason: 'optimistic write was visible locally');
    expect(raw.last, isFalse, reason: 'and rolled back');
    expect(seen, isNotEmpty);
    expect(seen, everyElement(isFalse), reason: 'the app never saw it');
  });

  testWidgets('Bug 5: an accepted "onboarding complete" is applied', (_) async {
    final uid = await createVerified('accepted@example.com');
    final repo = ProfileRepository(db);
    final done = Completer<void>();
    final sub = repo.watch(uid).listen((p) {
      if (p?.onboardingCompleted == true && !done.isCompleted) done.complete();
    });
    await repo.updatePreferences(uid, {'onboardingCompleted': true});
    await done.future.timeout(const Duration(seconds: 10));
    await sub.cancel();
  });

  testWidgets('Bug 5: a profile from an older build is reported, untouched', (
    _,
  ) async {
    final uid = await createVerified('legacy@example.com', profile: false);
    await seedRawDocumentAsAdmin('users/$uid', {
      'v': {'integerValue': '1'},
      'createdAt': {'timestampValue': '2026-11-29T09:59:44Z'},
    });
    Object? error;
    try {
      await ProfileRepository(db)
          .ensureProfile(FirebaseAuth.instance.currentUser!);
    } catch (e) {
      error = e;
    }
    expect((error as AppException?)?.code, AppErrorCode.incompatibleData);
    final data = (await db.doc('users/$uid').get()).data()!;
    expect(data.keys.toSet(), {'v', 'createdAt'});
    expect(UserProfile.isCompatible(data), isFalse);
  });

  testWidgets('Bug 3: an old-format subscription does not break the ledger', (
    _,
  ) async {
    final uid = await createVerified('ledger@example.com');
    await seedRawDocumentAsAdmin('users/$uid/subscriptions/legacy', {
      'v': {'integerValue': '1'},
      'name': {'stringValue': 'Old record'},
      'startDate': {'timestampValue': '2026-01-01T00:00:00Z'},
      'amountMinor': {'integerValue': '100'},
      'currency': {'stringValue': 'PKR'},
    });
    final repo = SubscriptionRepository(db);
    final list = await repo
        .watchAll(uid)
        .first
        .timeout(const Duration(seconds: 10));
    final unreadable = await repo
        .watchUnreadableCount(uid)
        .first
        .timeout(const Duration(seconds: 10));
    expect(list, isEmpty);
    expect(unreadable, 1);
  });
}
