// End-to-end authentication test against the Firebase emulators with the
// real Firestore security rules. Run with:
//   flutter test integration_test/auth_flow_test.dart \
//     --dart-define=USE_FIREBASE_EMULATORS=true
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onevault/app.dart';
import 'package:onevault/bootstrap.dart';
import 'package:onevault/core/config/app_config.dart';
import 'package:onevault/features/settings/data/profile_repository.dart';
import 'package:onevault/features/settings/domain/user_profile.dart';

import 'emulator_support.dart';

Future<void> pumpFor(WidgetTester tester, Duration d) async {
  final end = DateTime.now().add(d);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Pumps until [finder] matches or [timeout] elapses.
Future<void> waitFor(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 200));
    if (finder.evaluate().isNotEmpty) {
      // Let route transitions finish before interacting.
      await pumpFor(tester, const Duration(milliseconds: 900));
      return;
    }
  }
  throw TestFailure('Timed out waiting for $finder');
}

Future<void> enterField(WidgetTester tester, Key key, String text) async {
  final f = find.byKey(key);
  final editable = find.descendant(of: f, matching: find.byType(EditableText));
  await tester.enterText(editable.evaluate().isEmpty ? f : editable, text);
  await tester.pump();
}

/// Asserts that [future] fails with Firestore `permission-denied` and
/// nothing else.
Future<void> expectPermissionDenied(Future<Object?> future) async {
  try {
    await future;
  } on FirebaseException catch (e) {
    expect(e.code, 'permission-denied', reason: 'got ${e.code}: ${e.message}');
    return;
  }
  fail('Expected permission-denied, but the request succeeded.');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late List<Override> overrides;

  setUpAll(() async {
    expect(
      AppConfig.useFirebaseEmulators,
      isTrue,
      reason: 'Run with --dart-define=USE_FIREBASE_EMULATORS=true',
    );
    overrides = await bootstrap();
    // Start from a clean, signed-out device state.
    await FirebaseAuth.instance.signOut();
    await FirebaseFirestore.instance.clearPersistence().catchError((_) {});
    await AuthEmulator.clearAccounts();
    await FirestoreEmulator.clear();
  });

  testWidgets('register, verify, onboard, sign out, sign in, reset', (
    tester,
  ) async {
    const email = 'e2e.user@example.com';
    const password = 'goodpass1';

    await tester.pumpWidget(
      ProviderScope(overrides: overrides, child: const OneVaultApp()),
    );
    // Fresh install: the welcome/authentication screen comes first.
    // Welcome: three clear choices.
    await waitFor(tester, find.byKey(const Key('welcome-create-account')));
    expect(find.byKey(const Key('welcome-google')), findsOneWidget);
    expect(find.byKey(const Key('welcome-sign-in')), findsOneWidget);
    expect(find.byKey(const Key('appearance-continue')), findsNothing);
    debugPrint('TOUR:welcome');
    await pumpFor(tester, const Duration(seconds: 3));

    // Register.
    await tester.tap(find.byKey(const Key('welcome-create-account')));
    await waitFor(tester, find.byKey(const Key('register-name')));
    await enterField(tester, const Key('register-name'), 'E2E User');
    await enterField(tester, const Key('register-email'), email);
    await enterField(tester, const Key('register-password'), password);
    await enterField(tester, const Key('register-confirm'), password);
    // Submit twice (keyboard action + button): the form must register once.
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.tap(find.byKey(const Key('register-submit')));

    // Unverified users are held on the verification screen.
    await waitFor(tester, find.text('VERIFY EMAIL'));
    expect(find.text('HOME'), findsNothing);
    // Resend is on cooldown right after registration.
    expect(find.textContaining('Resend email in'), findsOneWidget);

    // Verify through the emulator's link, then refresh.
    await AuthEmulator.verifyEmail(email);
    await tester.tap(find.byKey(const Key('verify-check')));

    // Verified: the profile is created under the real rules -> onboarding,
    // which starts with the appearance step.
    await waitFor(tester, find.byKey(const Key('appearance-continue')));
    // 1-2. The session is authenticated and verified.
    final authUser = FirebaseAuth.instance.currentUser;
    expect(authUser, isNotNull);
    expect(authUser!.emailVerified, isTrue);
    expect(authUser.email, email);
    final uid = authUser.uid;
    final db = FirebaseFirestore.instance;

    // 3-4. The user's own profile exists with exactly the expected fields.
    final profile = await db.collection('users').doc(uid).get();
    expect(profile.exists, isTrue);
    final data = profile.data()!;
    expect(data['uid'], uid);
    expect(data['email'], email);
    expect(data['displayName'], 'E2E User');
    expect(data['currencyPreference'], 'PKR');
    expect(data['reminderLeadDays'], 3);
    expect(data['themePreference'], 'dark'); // default until chosen
    expect(data['aiEnabled'], isFalse);
    expect(data['notificationsEnabled'], isTrue);
    expect(data['onboardingCompleted'], isFalse);
    expect(data['defaultView'], 'list');
    expect(data['createdAt'], isA<Timestamp>());
    expect(data['updatedAt'], isA<Timestamp>());
    expect(data.keys.toSet(), UserProfile.fields);
    for (final key in data.keys) {
      expect(
        key.toLowerCase(),
        isNot(matches(RegExp('password|token|secret|card|credential'))),
        reason: 'unexpected sensitive field "$key"',
      );
    }

    // 5. Listing /users is denied with permission-denied specifically.
    await expectPermissionDenied(db.collection('users').get());

    // 6. Reading another user's existing profile is denied.
    await seedDocumentAsAdmin('users/someone-else', {
      'uid': 'someone-else',
      'email': 'other@example.com',
    });
    await expectPermissionDenied(
      db.collection('users').doc('someone-else').get(),
    );

    // 7. Creating the profile again never overwrites existing preferences.
    final repo = ProfileRepository(db);
    await repo.updatePreferences(uid, {
      'reminderLeadDays': 7,
      'currencyPreference': 'USD',
    });
    expect(await repo.ensureProfile(authUser), isFalse);
    final again = (await db.collection('users').doc(uid).get()).data()!;
    expect(again['reminderLeadDays'], 7);
    expect(again['currencyPreference'], 'USD');
    expect(again['createdAt'], data['createdAt']);

    // Appearance: Light applies at once and is saved to the account under
    // the real rules.
    debugPrint('TOUR:appearance');
    await pumpFor(tester, const Duration(seconds: 3));
    await tester.tap(find.byKey(const Key('appearance-light')));
    await pumpFor(tester, const Duration(seconds: 2));
    expect(
      Theme.of(tester.element(find.byKey(const Key('appearance-continue'))))
          .brightness,
      Brightness.light,
    );
    expect(
      (await db.collection('users').doc(uid).get()).data()!['themePreference'],
      'light',
    );
    await tester.tap(find.byKey(const Key('appearance-continue')));
    await waitFor(tester, find.byKey(const Key('onboarding-finish')));
    debugPrint('TOUR:setup_light');
    await pumpFor(tester, const Duration(seconds: 3));

    await tester.ensureVisible(find.byKey(const Key('onboarding-finish')));
    await tester.tap(find.byKey(const Key('onboarding-finish')));
    await waitFor(tester, find.text('HOME'));
    // Bug 5: Home is not left again once the server confirmed onboarding.
    await pumpFor(tester, const Duration(seconds: 5));
    expect(find.text('HOME'), findsOneWidget);
    expect(find.byKey(const Key('onboarding-finish')), findsNothing);
    expect(find.byKey(const Key('appearance-continue')), findsNothing);

    // Sign out.
    await tester.tap(find.text('SETTINGS'));
    await pumpFor(tester, const Duration(seconds: 1));
    final signOut = find.byKey(const Key('settings-sign-out'));
    await tester.scrollUntilVisible(
      signOut,
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(signOut);
    await pumpFor(tester, const Duration(milliseconds: 500));
    await tester.tap(signOut);
    await waitFor(tester, find.byType(AlertDialog));
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Sign out'),
      ),
    );
    await waitFor(tester, find.text('Continue with Google'));
    // Signed out: the authentication screen, not appearance.
    expect(find.byKey(const Key('appearance-continue')), findsNothing);

    // Invalid credentials.
    await tester.tap(find.text('Sign in with email'));
    await waitFor(tester, find.byKey(const Key('login-email')));
    await enterField(tester, const Key('login-email'), email);
    await enterField(tester, const Key('login-password'), 'wrongpass9');
    await tester.tap(find.byKey(const Key('login-submit')));
    await waitFor(tester, find.text('Incorrect email or password.'));

    // Password reset link.
    // The emulator keeps its outbox across account clears, so compare.
    final resetsBefore = await AuthEmulator.resetEmailCount(email);
    await tester.tap(find.text('Forgot password?'));
    await waitFor(tester, find.byKey(const Key('reset-submit')));
    await tester.tap(find.byKey(const Key('reset-submit')));
    await waitFor(tester, find.textContaining('Check your inbox'));
    expect(await AuthEmulator.resetEmailCount(email), resetsBefore + 1);
    await tester.tap(find.text('Back to sign in'));
    await waitFor(tester, find.byKey(const Key('login-email')));

    // Existing-user sign-in restores the session with preferences intact.
    await enterField(tester, const Key('login-email'), email);
    await enterField(tester, const Key('login-password'), password);
    await tester.tap(find.byKey(const Key('login-submit')));
    await waitFor(tester, find.text('HOME'));
    await pumpFor(tester, const Duration(seconds: 3));
    expect(find.text('HOME'), findsOneWidget);
    expect(find.byKey(const Key('onboarding-finish')), findsNothing);
    expect(find.byKey(const Key('appearance-continue')), findsNothing);
    // The account's own theme (Light) is restored after signing in again.
    expect(
      Theme.of(tester.element(find.text('HOME'))).brightness,
      Brightness.light,
    );
    final after = await FirebaseFirestore.instance.doc('users/$uid').get();
    expect(after.data()!['onboardingCompleted'], isTrue);
    expect(after.data()!['createdAt'], data['createdAt']);
    // Preferences survived sign-out and sign-in.
    expect(after.data()!['reminderLeadDays'], 7);
    expect(after.data()!['currencyPreference'], 'USD');
  });
}
