import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:mock_exceptions/mock_exceptions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/test_app.dart';

MockUser verifiedUser() => MockUser(
  uid: 'u1',
  email: 'u1@example.com',
  displayName: 'Test User',
  isEmailVerified: true,
);

void main() {
  testWidgets('signed-out users see the welcome screen', (tester) async {
    setViewport(tester, a16Size);
    final backend = await testBackend();
    await pumpOneVault(tester, backend);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Sign in with email'), findsOneWidget);
  });

  testWidgets('email sign-in, profile creation, onboarding and home', (
    tester,
  ) async {
    setViewport(tester, a16Size);
    final backend = await testBackend(user: verifiedUser());
    await pumpOneVault(tester, backend);

    await tester.tap(find.text('Sign in with email'));
    await settle(tester);
    expect(find.text('WELCOME BACK'), findsOneWidget);

    // Validation errors before submitting.
    await tester.tap(find.byKey(const Key('login-submit')));
    await settle(tester);
    expect(find.text('Enter your email address.'), findsOneWidget);
    expect(find.text('Enter your password.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('login-email')),
      'u1@example.com',
    );
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('login-password')),
        matching: find.byType(EditableText),
      ),
      'goodpass1',
    );
    await tester.tap(find.byKey(const Key('login-submit')));
    await settle(tester, frames: 40);

    // Profile is created idempotently and onboarding is shown.
    final profile = await backend.firestore.doc('users/u1').get();
    expect(profile.exists, isTrue);
    expect(profile.data()!['onboardingCompleted'], isFalse);
    // Onboarding starts with appearance (after authentication).
    expect(find.byKey(const Key('appearance-continue')), findsOneWidget);
    await tester.tap(find.byKey(const Key('appearance-continue')));
    await settle(tester);
    expect(find.byKey(const Key('onboarding-finish')), findsOneWidget);

    // A choice the user makes during onboarding is saved.
    await tester.ensureVisible(find.text('7 days'));
    await tester.tap(find.text('7 days'));
    await settle(tester);
    await tester.ensureVisible(find.byKey(const Key('onboarding-finish')));
    await tester.tap(find.byKey(const Key('onboarding-finish')));
    await settle(tester, frames: 40);
    final after = await backend.firestore.doc('users/u1').get();
    expect(after.data()!['onboardingCompleted'], isTrue);
    expect(after.data()!['reminderLeadDays'], 7);
    expect(after.data()!['currencyPreference'], 'PKR');
    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets('invalid credentials show a clear error', (tester) async {
    setViewport(tester, a16Size);
    final backend = await testBackend(user: verifiedUser());
    whenCalling(Invocation.method(#signInWithEmailAndPassword, null))
        .on(backend.auth)
        .thenThrow(FirebaseAuthException(code: 'invalid-credential'));
    await pumpOneVault(tester, backend);
    await tester.tap(find.text('Sign in with email'));
    await settle(tester);
    await tester.enterText(
      find.byKey(const Key('login-email')),
      'u1@example.com',
    );
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('login-password')),
        matching: find.byType(EditableText),
      ),
      'wrongpass1',
    );
    await tester.tap(find.byKey(const Key('login-submit')));
    await settle(tester);
    expect(find.text('Incorrect email or password.'), findsOneWidget);
    expect(find.text('HOME'), findsNothing);
  });

  testWidgets('unverified users are held on the verification screen', (
    tester,
  ) async {
    setViewport(tester, a16Size);
    final backend = await testBackend(
      user: MockUser(
        uid: 'u2',
        email: 'u2@example.com',
        isEmailVerified: false,
      ),
      signedIn: true,
    );
    await pumpOneVault(tester, backend);
    expect(find.text('VERIFY EMAIL'), findsOneWidget);
    expect(find.byKey(const Key('verify-resend')), findsOneWidget);
    expect(find.text('HOME'), findsNothing);
    // No profile is created for unverified users.
    expect((await backend.firestore.doc('users/u2').get()).exists, isFalse);
    // Unmount to stop the verification polling timer.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'session restore goes straight home and logout returns to welcome',
    (tester) async {
      setViewport(tester, a16Size);
      final backend = await testBackend(user: verifiedUser(), signedIn: true);
      await backend.firestore.doc('users/u1').set({
        'uid': 'u1',
        'displayName': 'Test User',
        'email': 'u1@example.com',
        'currencyPreference': 'USD',
        'reminderLeadDays': 7,
        'themePreference': 'dark',
        'aiEnabled': false,
        'notificationsEnabled': true,
        'onboardingCompleted': true,
        'defaultView': 'list',
      });
      await pumpOneVault(tester, backend);
      expect(find.text('HOME'), findsOneWidget);

      // Preferences were preserved by the idempotent profile bootstrap.
      final data = (await backend.firestore.doc('users/u1').get()).data()!;
      expect(data['currencyPreference'], 'USD');
      expect(data['reminderLeadDays'], 7);

      await tester.tap(find.text('SETTINGS'));
      await settle(tester);
      final row = find.byKey(const Key('settings-sign-out'));
      await tester.scrollUntilVisible(
        row,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.ensureVisible(row);
      await settle(tester);
      await tester.tap(row);
      await settle(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Sign out'),
        ),
      );
      await settle(tester);
      expect(find.text('Continue with Google'), findsOneWidget);
    },
  );

  for (final size in [a16Size, smallSize]) {
    for (final scale in [1.0, 1.6, 2.0]) {
      testWidgets('auth screens fit at $size x$scale', (tester) async {
        setViewport(tester, size, textScale: scale);
        final backend = await testBackend();
        await pumpOneVault(tester, backend);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('Sign in with email'));
        await tester.tap(find.text('Sign in with email'));
        await settle(tester);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('Create account'));
        await settle(tester);
        await tester.tap(find.text('Create account'));
        await settle(tester);
        expect(find.byKey(const Key('register-submit')), findsOneWidget);
        await settle(tester);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
