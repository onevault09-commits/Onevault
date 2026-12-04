// Account deletion against the Firebase emulators with the real rules:
//   flutter test integration_test/account_deletion_test.dart \
//     --dart-define=USE_FIREBASE_EMULATORS=true
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:onevault/bootstrap.dart';
import 'package:onevault/core/errors/app_exception.dart';
import 'package:onevault/core/utils/local_date.dart';
import 'package:onevault/features/authentication/application/auth_providers.dart';
import 'package:onevault/features/receipts/application/receipt_import.dart';
import 'package:onevault/features/receipts/domain/receipt.dart';
import 'package:onevault/features/receipts/domain/receipt_extraction.dart';
import 'package:onevault/features/settings/application/account_deletion.dart';
import 'package:onevault/features/settings/data/profile_repository.dart';
import 'package:onevault/features/subscriptions/data/subscription_repository.dart';
import 'package:onevault/features/subscriptions/domain/subscription.dart';

import 'emulator_support.dart';

Subscription sub(String name, int amount) => Subscription(
  id: '',
  serviceName: name,
  amountMinor: amount,
  currency: 'PKR',
  interval: BillingInterval.monthly,
  startDate: LocalDate(2026, 9, 1),
  firstBillingDate: LocalDate(2026, 9, 1),
  category: SubscriptionCategory.other,
  status: SubscriptionStatus.active,
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late List<Override> overrides;
  late FirebaseFirestore db;

  setUpAll(() async {
    overrides = await bootstrap();
    db = FirebaseFirestore.instance;
    await FirebaseAuth.instance.signOut();
    await AuthEmulator.clearAccounts();
    await FirestoreEmulator.clear();
  });

  Future<(String, ProviderContainer)> seededUser(String email) async {
    final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
      email: email,
      password: 'goodpass1',
    );
    await cred.user!.sendEmailVerification();
    await AuthEmulator.verifyEmail(email);
    await FirebaseAuth.instance.currentUser!.reload();
    await FirebaseAuth.instance.currentUser!.getIdToken(true);
    final uid = FirebaseAuth.instance.currentUser!.uid;
    await ProfileRepository(db)
        .ensureProfile(FirebaseAuth.instance.currentUser!);
    final repo = SubscriptionRepository(db);
    for (final (name, amount) in [('Netflix', 110000), ('Spotify', 34900)]) {
      final (id, _) = await repo.create(uid, sub(name, amount));
      final s = (await repo.watchAll(uid).first).firstWhere((x) => x.id == id);
      await repo.update(
        uid,
        s,
        s.copyWith(amountMinor: amount + 100),
      ); // extra history
    }
    final container = ProviderContainer(overrides: overrides);
    container.listen(authUserProvider, (_, _) {});
    for (var i = 0; i < 50 && container.read(currentUidProvider) != uid; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    await container
        .read(receiptActionsProvider)
        .save(
          Receipt(
            id: '',
            merchant: 'Netflix',
            amountMinor: 110000,
            currency: 'PKR',
            date: LocalDate(2026, 9, 6),
            kind: ReceiptKind.subscription,
            source: ReceiptSource.camera,
          ),
        );
    return (uid, container);
  }

  testWidgets('wrong password deletes nothing', (_) async {
    final (uid, container) = await seededUser('keep.me@example.com');
    addTearDown(container.dispose);
    final before = await listUserDocumentsAsAdmin(uid);
    expect(
      before.length,
      greaterThanOrEqualTo(8),
    ); // profile, 2 subs, 4 events, receipt
    await expectLater(
      container.read(accountDeletionProvider).run(password: 'wrong-password-1'),
      throwsA(isA<AppException>()),
    );
    expect(await listUserDocumentsAsAdmin(uid), unorderedEquals(before));
    expect(await authAccountExists(uid), isTrue);
    await FirebaseAuth.instance.signOut();
  });

  testWidgets('deletes every document, all history, and the login', (_) async {
    final (uid, container) = await seededUser('delete.me@example.com');
    addTearDown(container.dispose);
    // An earlier interrupted attempt left one subscription frozen.
    final first =
        (await db.collection('users/$uid/subscriptions').get()).docs.first;
    await first.reference.update({
      'pendingDeletion': true,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    final steps = <DeletionStep>[];
    await container
        .read(accountDeletionProvider)
        .run(password: 'goodpass1', onStep: steps.add);

    expect(steps.first, DeletionStep.confirmingIdentity);
    expect(steps.last, DeletionStep.done);
    expect(await listUserDocumentsAsAdmin(uid), isEmpty);
    expect(await authAccountExists(uid), isFalse);
    expect(FirebaseAuth.instance.currentUser, isNull);
  });
}
