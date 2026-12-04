// Regression tests for the bugs reported from the Galaxy A16 (2026-11-30)
// and the corrected first-launch order: splash → authentication →
// appearance → setup → Home. Root cause on the device: the live project held data and
// security rules from an older, incompatible OneVault build, and the app
// handled the resulting rejections and unreadable data badly.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mock_exceptions/mock_exceptions.dart';
import 'package:onevault/core/routing/routes.dart';
import 'package:onevault/core/widgets/ov_brand.dart';
import 'package:onevault/features/authentication/application/auth_providers.dart';
import 'package:onevault/features/settings/data/profile_repository.dart';
import 'package:onevault/features/settings/domain/user_profile.dart';
import 'package:onevault/features/subscriptions/application/ledger_providers.dart';
import 'package:onevault/features/subscriptions/domain/subscription.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../helpers/real_fonts.dart';
import '../helpers/test_app.dart';

MockUser _user([String uid = 'u1']) => MockUser(
  uid: uid,
  email: '$uid@example.com',
  displayName: 'Test User',
  isEmailVerified: true,
);

String _location(WidgetTester tester) =>
    GoRouter.of(tester.element(find.byType(Scaffold).first))
        .routerDelegate
        .currentConfiguration
        .last
        .matchedLocation;

Brightness _brightness(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(Scaffold).first)).brightness;

Map<String, Object?> _validSub(String name) => {
  'serviceName': name,
  'plan': '',
  'amountMinor': 150000,
  'currency': 'PKR',
  'interval': 'monthly',
  'startDate': '2026-01-15',
  'firstBillingDate': '2026-01-15',
  'category': 'streaming',
  'status': 'active',
  'archived': false,
  'source': 'manual',
  'pendingDeletion': false,
};

/// A profile repository whose creation never finishes (keeps the splash).
class _SlowProfiles extends ProfileRepository {
  _SlowProfiles(super.db);
  @override
  Future<bool> ensureProfile(User user, {UserProfile? defaults}) =>
      Completer<bool>().future;
  @override
  Stream<UserProfile?> watch(String uid) => const Stream.empty();
}

/// Cold restart: a new app instance over the same stored data (Firestore
/// documents and device settings). Auth is re-created with the same user,
/// as Firebase restores a persisted session on launch.
Future<TestBackend> _restart(WidgetTester tester, TestBackend b) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump();
  final signedIn = b.auth.currentUser != null;
  final next = TestBackend(
    auth: MockFirebaseAuth(mockUser: _user(), signedIn: signedIn),
    firestore: b.firestore,
    local: b.local,
  );
  await pumpOneVault(tester, next);
  return next;
}

void main() {
  group('Flow order: authentication before appearance', () {
    testWidgets('fresh install: splash → welcome with three options; no '
        'appearance before sign-in', (tester) async {
      setViewport(tester, smallSize);
      final b = await testBackend();
      await pumpOneVault(tester, b);
      expect(_location(tester), Routes.welcome);
      expect(find.byKey(const Key('appearance-continue')), findsNothing);
      for (final k in [
        'welcome-google',
        'welcome-create-account',
        'welcome-sign-in',
      ]) {
        await tester.ensureVisible(find.byKey(Key(k)));
        expect(find.byKey(Key(k)), findsOneWidget);
      }
      await tester.tap(find.byKey(const Key('welcome-create-account')));
      await settle(tester);
      expect(_location(tester), Routes.register);
      await tester.pageBack();
      await settle(tester);
      await tester.ensureVisible(find.byKey(const Key('welcome-sign-in')));
      await tester.tap(find.byKey(const Key('welcome-sign-in')));
      await settle(tester);
      expect(_location(tester), Routes.login);
      expect(b.auth.currentUser, isNull, reason: 'nothing signed in');
    });

    test('state machine: each session state has exactly one place', () {
      for (final loc in [Routes.home, Routes.onboarding, '/settings']) {
        expect(sessionRedirect(SessionStatus.signedOut, loc), Routes.welcome);
      }
      expect(sessionRedirect(SessionStatus.signedOut, Routes.login), isNull);
      expect(
        sessionRedirect(SessionStatus.unverified, Routes.home),
        Routes.verifyEmail,
      );
      expect(
        sessionRedirect(SessionStatus.onboarding, Routes.home),
        Routes.onboarding,
      );
      expect(
        sessionRedirect(SessionStatus.onboarding, Routes.welcome),
        Routes.onboarding,
      );
      for (final gate in [
        Routes.onboarding,
        Routes.splash,
        Routes.welcome,
        Routes.login,
      ]) {
        expect(sessionRedirect(SessionStatus.ready, gate), Routes.home);
      }
      expect(sessionRedirect(SessionStatus.ready, '/settings'), isNull);
    });

    for (final (choice, platform, expected) in [
      (ThemePreference.light, Brightness.dark, Brightness.light),
      (ThemePreference.dark, Brightness.light, Brightness.dark),
      (ThemePreference.system, Brightness.light, Brightness.light),
      (ThemePreference.system, Brightness.dark, Brightness.dark),
    ]) {
      testWidgets('sign in → appearance ${choice.name} (phone '
          '${platform.name}) → setup → Home; kept after restart', (
        tester,
      ) async {
        setViewport(tester, smallSize);
        tester.platformDispatcher.platformBrightnessTestValue = platform;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        final b = await testBackend(user: _user());
        await pumpOneVault(tester, b);
        expect(_location(tester), Routes.welcome);
        await b.auth.signInWithEmailAndPassword(
          email: 'u1@example.com',
          password: 'password12',
        );
        await settle(tester);
        expect(_location(tester), Routes.onboarding);
        // Step 1 is appearance.
        expect(find.byKey(const Key('appearance-continue')), findsOneWidget);
        await tester.tap(find.byKey(Key('appearance-${choice.name}')));
        await settle(tester);
        expect(_brightness(tester), expected);
        final saved = (await b.firestore.doc('users/u1').get()).data()!;
        expect(saved['themePreference'], choice.name);
        await tester.tap(find.byKey(const Key('appearance-continue')));
        await settle(tester);
        expect(_location(tester), Routes.onboarding, reason: 'step 2');
        expect(_brightness(tester), expected, reason: 'kept on step 2');
        await tester.ensureVisible(find.byKey(const Key('onboarding-finish')));
        await tester.tap(find.byKey(const Key('onboarding-finish')));
        await settle(tester);
        expect(_location(tester), Routes.home);
        expect(_brightness(tester), expected);
        await _restart(tester, b);
        expect(
          _location(tester),
          Routes.home,
          reason: 'onboarding not repeated',
        );
        expect(_brightness(tester), expected, reason: 'after restart');
      });
    }

    testWidgets('returning user with completed setup goes straight to Home', (
      tester,
    ) async {
      setViewport(tester, a16Size);
      final b = await readyBackend();
      await b.firestore.doc('users/u1').update({'themePreference': 'light'});
      await pumpOneVault(tester, b);
      expect(_location(tester), Routes.home);
      expect(find.byKey(const Key('appearance-continue')), findsNothing);
      expect(_brightness(tester), Brightness.light);
    });

    testWidgets('a rejected appearance change is rolled back and explained', (
      tester,
    ) async {
      setViewport(tester, smallSize);
      final b = await readyBackend();
      await b.firestore.doc('users/u1').update({'onboardingCompleted': false});
      await pumpOneVault(tester, b);
      whenCalling(Invocation.method(#update, null))
          .on(b.firestore.doc('users/u1'))
          .thenThrow(
            FirebaseException(
              plugin: 'cloud_firestore',
              code: 'permission-denied',
            ),
          );
      await tester.tap(find.byKey(const Key('appearance-light')));
      await settle(tester);
      expect(_brightness(tester), Brightness.dark, reason: 'rolled back');
      expect(
        find.byKey(const Key('setup-firestoreRulesDenied')),
        findsOneWidget,
      );
      expect(_location(tester), Routes.onboarding);
    });

    testWidgets('Home: Dark → Light → System never navigates; restart, '
        'sign-out and sign-in keep the right place', (tester) async {
      setViewport(tester, a16Size);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      var b = await readyBackend();
      await pumpOneVault(tester, b);
      expect(_location(tester), Routes.home);
      await tester.tap(find.text('SETTINGS'));
      await settle(tester);
      for (final (label, expected) in [
        ('Light', Brightness.light),
        ('System', Brightness.dark),
        ('Dark', Brightness.dark),
      ]) {
        await tester.tap(find.text('Theme'));
        await settle(tester);
        await tester.tap(find.text(label).last);
        await settle(tester);
        expect(_location(tester), Routes.settings, reason: label);
        expect(_brightness(tester), expected, reason: label);
      }
      await tester.tap(find.text('HOME'));
      await settle(tester);
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(_location(tester), Routes.home);

      b = await _restart(tester, b);
      expect(_location(tester), Routes.home);

      // Sign out → authentication, never appearance.
      await tester.tap(find.text('SETTINGS'));
      await settle(tester);
      final out = find.byKey(const Key('settings-sign-out'));
      final list = find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      );
      for (var i = 0; i < 20 && out.hitTestable().evaluate().isEmpty; i++) {
        await tester.drag(
          list.first,
          const Offset(0, -300),
          warnIfMissed: false,
        );
        await settle(tester, frames: 3);
      }
      await tester.ensureVisible(out);
      await settle(tester);
      await tester.tap(out);
      await settle(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Sign out'),
        ),
      );
      await settle(tester);
      expect(_location(tester), Routes.welcome);
      expect(find.byKey(const Key('appearance-continue')), findsNothing);

      // Sign in again → Home, setup not repeated.
      await b.auth.signInWithEmailAndPassword(
        email: 'u1@example.com',
        password: 'password12',
      );
      await settle(tester);
      expect(_location(tester), Routes.home);
      expect(find.byKey(const Key('appearance-continue')), findsNothing);
    });
  });

  group('Bug 2 — splash centring', () {
    // Real fonts: with the wide test font the tagline fills the width and
    // hides the bug; on the phone the narrower fonts exposed it.
    setUpAll(loadRealFonts);
    for (final size in [smallSize, a16Size]) {
      testWidgets('wordmark is centred at ${size.width.toInt()} wide', (
        tester,
      ) async {
        setViewport(tester, size);
        final b = await testBackend(user: _user(), signedIn: true);
        await pumpOneVault(
          tester,
          b,
          extra: [
            profileRepositoryProvider.overrideWithValue(
              _SlowProfiles(b.firestore),
            ),
          ],
        );
        expect(_location(tester), Routes.splash);
        final mark = tester.getRect(find.byType(OvWordmark));
        expect(mark.center.dx, moreOrLessEquals(size.width / 2, epsilon: 1));
      });
    }
  });

  group('Bug 3 — loading subscriptions', () {
    testWidgets('an old-format record is skipped and reported, the rest load', (
      tester,
    ) async {
      setViewport(tester, a16Size);
      final b = await readyBackend();
      final col = b.firestore.collection('users/u1/subscriptions');
      await col.doc('good').set(_validSub('Netflix'));
      // Written by the older build: different field names, startDate is a
      // timestamp (this used to throw and fail the whole ledger).
      await col.doc('legacy').set({
        'v': 1,
        'name': 'Old record',
        'startDate': Timestamp.fromDate(DateTime(2026, 1, 1)),
        'amountMinor': 100,
        'currency': 'PKR',
      });
      await pumpOneVault(tester, b);
      expect(find.text('Netflix'), findsOneWidget);
      expect(find.byKey(const Key('home-unreadable')), findsOneWidget);
      expect(find.textContaining('Could not load'), findsNothing);
      // Nothing was changed or deleted.
      expect((await col.doc('legacy').get()).exists, isTrue);
    });

    testWidgets('a new account sees the empty state, not an error', (
      tester,
    ) async {
      setViewport(tester, a16Size);
      final b = await readyBackend();
      await pumpOneVault(tester, b);
      expect(find.text('Nothing tracked yet'), findsOneWidget);
      expect(find.byKey(const Key('home-unreadable')), findsNothing);
    });

    for (final (code, key) in [
      ('permission-denied', 'ledger-error-permission'),
      ('unavailable', 'ledger-error-offline'),
      ('internal', 'ledger-error-unexpected'),
    ]) {
      testWidgets('$code is shown as $key and Retry re-subscribes', (
        tester,
      ) async {
        setViewport(tester, smallSize);
        final b = await readyBackend();
        var subscriptions = 0;
        await pumpOneVault(
          tester,
          b,
          extra: [
            subscriptionsProvider.overrideWith((ref) {
              subscriptions++;
              return Stream<List<Subscription>>.error(
                FirebaseException(plugin: 'cloud_firestore', code: code),
              );
            }),
          ],
        );
        expect(find.byKey(Key(key)), findsOneWidget);
        expect(find.textContaining('Check your connection'), findsNothing);
        final before = subscriptions;
        await tester.ensureVisible(find.text('Retry'));
        await tester.tap(find.text('Retry'));
        await settle(tester);
        expect(subscriptions, greaterThan(before));
      });
    }

    test('unauthenticated users never reach Home', () {
      expect(
        sessionRedirect(SessionStatus.signedOut, Routes.home),
        Routes.welcome,
      );
    });
  });

  group('Legacy data and rejected writes', () {
    testWidgets('a profile from an older build is explained, not onboarded', (
      tester,
    ) async {
      setViewport(tester, smallSize);
      final b = await testBackend(user: _user(), signedIn: true);
      await b.firestore.doc('users/u1').set({
        'v': 1,
        'createdAt': Timestamp.fromDate(DateTime(2026, 11, 29)),
      });
      await pumpOneVault(tester, b);
      expect(_location(tester), Routes.splash);
      expect(find.byKey(const Key('setup-legacyData')), findsOneWidget);
      expect(find.byKey(const Key('onboarding-finish')), findsNothing);
      // Left untouched.
      final doc = (await b.firestore.doc('users/u1').get()).data()!;
      expect(doc.keys.toSet(), {'v', 'createdAt'});
    });

    testWidgets(
      'a rejected "Get started" stays on onboarding with the reason',
      (tester) async {
        setViewport(tester, smallSize);
        final b = await readyBackend();
        await b.firestore.doc('users/u1').update({
          'onboardingCompleted': false,
        });
        await pumpOneVault(tester, b);
        expect(_location(tester), Routes.onboarding);
        whenCalling(Invocation.method(#update, null))
            .on(b.firestore.doc('users/u1'))
            .thenThrow(
              FirebaseException(
                plugin: 'cloud_firestore',
                code: 'permission-denied',
              ),
            );
        await tester.tap(find.byKey(const Key('appearance-continue')));
        await settle(tester);
        await tester.ensureVisible(find.byKey(const Key('onboarding-finish')));
        await tester.tap(find.byKey(const Key('onboarding-finish')));
        await settle(tester);
        expect(_location(tester), Routes.onboarding);
        expect(
          find.byKey(const Key('setup-firestoreRulesDenied')),
          findsOneWidget,
        );
      },
    );
  });
}
