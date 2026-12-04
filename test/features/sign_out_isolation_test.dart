import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onevault/features/authentication/application/auth_providers.dart';
import 'package:onevault/features/settings/application/theme_controller.dart';
import 'package:onevault/features/settings/domain/user_profile.dart';

import '../helpers/test_app.dart';

Future<void> seedProfile(TestBackend b, String uid, String theme) =>
    b.firestore.doc('users/$uid').set({
      'uid': uid,
      'displayName': uid,
      'email': '$uid@example.com',
      'currencyPreference': 'PKR',
      'reminderLeadDays': 3,
      'themePreference': theme,
      'aiEnabled': false,
      'notificationsEnabled': true,
      'onboardingCompleted': true,
      'defaultView': 'list',
    });

Future<void> openSignOut(WidgetTester tester) async {
  await tester.tap(find.text('SETTINGS'));
  await settle(tester);
  final row = find.byKey(const Key('settings-sign-out'));
  await tester.scrollUntilVisible(
    row,
    200,
    scrollable: find.byType(Scrollable).last,
  );
  await tester.ensureVisible(row);
  await settle(tester, frames: 5);
  await tester.tap(row);
  await settle(tester);
  await tester.tap(
    find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('Sign out'),
    ),
  );
  await settle(tester);
}

Future<void> signInAs(WidgetTester tester, TestBackend b, String uid) async {
  b.auth.mockUser = MockUser(
    uid: uid,
    email: '$uid@example.com',
    isEmailVerified: true,
  );
  await tester.tap(find.text('Sign in with email'));
  await settle(tester);
  await tester.enterText(
    find.byKey(const Key('login-email')),
    '$uid@example.com',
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
}

Brightness renderedBrightness(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(Scaffold).first)).brightness;

void main() {
  group('local cache isolation on sign-out', () {
    testWidgets('normal sign-out clears the cache after the session ends', (
      tester,
    ) async {
      setViewport(tester, a16Size);
      final b = await readyBackend();
      b.sessionCache.signedIn = () => b.auth.currentUser != null;
      await pumpOneVault(tester, b);
      await openSignOut(tester);
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.text('Changes not synced yet'), findsNothing);
      expect(b.sessionCache.clears, 1);
      expect(b.sessionCache.signedInAtClear, [false]);
    });

    testWidgets('unsynced changes: Stay keeps the session, data and cache', (
      tester,
    ) async {
      setViewport(tester, a16Size);
      final b = await readyBackend();
      await b.local.setString('gmailEmail', 'me@gmail.com');
      b.sessionCache.unsynced = true;
      await pumpOneVault(tester, b);
      await openSignOut(tester);
      expect(find.text('Changes not synced yet'), findsOneWidget);
      await tester.tap(find.byKey(const Key('signout-stay')));
      await settle(tester);
      expect(b.auth.currentUser, isNotNull);
      expect(find.text('Continue with Google'), findsNothing);
      expect(b.sessionCache.clears, 0);
      // Nothing about the account was cleared.
      expect(b.local.getString('gmailEmail'), 'me@gmail.com');
    });

    testWidgets('unsynced changes: discarding requires the explicit choice', (
      tester,
    ) async {
      setViewport(tester, a16Size);
      final b = await readyBackend();
      b.sessionCache.unsynced = true;
      b.sessionCache.signedIn = () => b.auth.currentUser != null;
      await pumpOneVault(tester, b);
      await openSignOut(tester);
      await tester.tap(find.byKey(const Key('signout-discard')));
      await settle(tester);
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(b.sessionCache.clears, 1);
      expect(b.sessionCache.signedInAtClear, [false]);
    });
  });

  group('theme during account switching', () {
    testWidgets('Alice signs out, Bob signs in: never Alice\'s theme for Bob', (
      tester,
    ) async {
      setViewport(tester, a16Size);
      final b = await testBackend(
        user: MockUser(
          uid: 'alice',
          email: 'alice@example.com',
          isEmailVerified: true,
        ),
        signedIn: true,
      );
      await seedProfile(b, 'alice', 'light');
      await seedProfile(b, 'bob', 'system');
      await b.local.setBool('notifPrompted', true);
      await pumpOneVault(tester, b);
      final c = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      expect(c.read(themeControllerProvider), ThemePreference.light);
      expect(renderedBrightness(tester), Brightness.light);

      // Record every theme value together with whose profile was loaded.
      final history = <(ThemePreference, String?)>[];
      c.listen(themeControllerProvider, (_, t) {
        history.add((t, c.read(profileProvider).value?.uid));
      });

      await openSignOut(tester);
      // Welcome screen: default theme, not Alice's.
      expect(c.read(themeControllerProvider), ThemeController.fallback);
      expect(renderedBrightness(tester), Brightness.dark);
      expect(b.local.themeOwner, isNull);

      await signInAs(tester, b, 'bob');
      expect(find.text('HOME'), findsOneWidget);
      expect(c.read(themeControllerProvider), ThemePreference.system);
      expect(b.local.themeOwner, 'bob');

      // Alice's theme never appeared after she signed out.
      expect(history.where((h) => h.$1 == ThemePreference.light), isEmpty);
      // Bob's theme was applied only once Bob's own profile was loaded.
      for (final h in history.where((h) => h.$1 == ThemePreference.system)) {
        expect(h.$2, 'bob');
      }
      // Alice's stored preference is untouched.
      expect(
        (await b.firestore.doc('users/alice').get()).data()!['themePreference'],
        'light',
      );
    });

    testWidgets('cold start restores the same account\'s theme immediately', (
      tester,
    ) async {
      setViewport(tester, a16Size);
      final b = await testBackend(
        user: MockUser(
          uid: 'alice',
          email: 'alice@example.com',
          isEmailVerified: true,
        ),
        signedIn: true,
      );
      await seedProfile(b, 'alice', 'light');
      await b.local.setTheme(ThemePreference.light, ownerUid: 'alice');
      await pumpOneVault(tester, b);
      final c = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      expect(c.read(themeControllerProvider), ThemePreference.light);
    });

    testWidgets('a saved theme from another account is not applied', (
      tester,
    ) async {
      setViewport(tester, a16Size);
      final b = await testBackend(
        user: MockUser(
          uid: 'bob',
          email: 'bob@example.com',
          isEmailVerified: true,
        ),
        signedIn: true,
      );
      await seedProfile(b, 'bob', 'dark');
      // Stale light theme left by someone else (e.g. an interrupted sign-out).
      await b.local.setTheme(ThemePreference.light, ownerUid: 'alice');
      await pumpOneVault(tester, b);
      final c = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      expect(c.read(themeControllerProvider), ThemePreference.dark);
      expect(b.local.themeOwner, 'bob');
    });
  });
}
