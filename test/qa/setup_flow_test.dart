import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mock_exceptions/mock_exceptions.dart';
import 'package:onevault/core/errors/app_exception.dart';
import 'package:onevault/core/errors/setup_issue.dart';
import 'package:onevault/features/authentication/application/auth_providers.dart';
import 'package:onevault/features/authentication/data/auth_repository.dart';
import 'package:onevault/features/authentication/presentation/setup_required_app.dart';
import 'package:onevault/features/settings/data/profile_repository.dart';
import 'package:onevault/features/settings/domain/user_profile.dart';

import '../helpers/test_app.dart';

/// Profile repository whose creation fails like a live project without
/// the OneVault rules (or without a database).
class _FailingProfiles extends ProfileRepository {
  _FailingProfiles(super.db, this.error);
  final Object error;
  int attempts = 0;

  @override
  Future<bool> ensureProfile(User user, {UserProfile? defaults}) async {
    attempts++;
    throw error;
  }

  @override
  Stream<UserProfile?> watch(String uid) => Stream.value(null);
}

/// Google sign-in rejected by the provider configuration.
class _MisconfiguredGoogle extends AuthRepository {
  _MisconfiguredGoogle(FirebaseAuth auth) : super(auth, GoogleSignIn.instance);

  @override
  Future<void> signInWithGoogle() async => throw const AppException(
    AppErrorCode.notConfigured,
    'Google sign-in is not configured correctly for this build.',
    cause: 'GoogleSignInException(providerConfigurationError, [28444])',
  );
}

Future<void> _submitLogin(WidgetTester tester) async {
  await tester.enterText(find.byKey(const Key('login-email')), 'a@b.co');
  await tester.enterText(
    find.descendant(
      of: find.byKey(const Key('login-password')),
      matching: find.byType(EditableText),
    ),
    'password12',
  );
  await tester.tap(find.byKey(const Key('login-submit')));
  await settle(tester);
}

MockUser verifiedUser() => MockUser(
  uid: 'u1',
  email: 'u1@example.com',
  displayName: 'U One',
  isEmailVerified: true,
);

String _location(WidgetTester tester) {
  final ctx = tester.element(find.byType(Scaffold).first);
  return GoRouter.of(ctx)
      .routerDelegate
      .currentConfiguration
      .last
      .matchedLocation;
}

void main() {
  group('SetupIssue classification', () {
    test('permission-denied on profile creation means rules missing', () {
      expect(
        SetupIssue.forProfileFailure(
          FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
          ),
        ),
        SetupIssue.firestoreRulesDenied,
      );
      expect(
        SetupIssue.forProfileFailure(
          AppException.from(
            FirebaseException(
              plugin: 'cloud_firestore',
              code: 'permission-denied',
            ),
          ),
        ),
        SetupIssue.firestoreRulesDenied,
      );
    });

    test('a missing database is recognised', () {
      expect(
        SetupIssue.forProfileFailure(
          FirebaseException(
            plugin: 'cloud_firestore',
            code: 'not-found',
            message: 'The database (default) does not exist for project x',
          ),
        ),
        SetupIssue.firestoreMissing,
      );
    });

    test('connection failures are not reported as setup problems', () {
      expect(
        SetupIssue.forProfileFailure(
          FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
        ),
        isNull,
      );
    });
  });

  testWidgets('disabled Email/Password: persistent setup steps on the login '
      'screen, no redirect', (tester) async {
    setViewport(tester, smallSize);
    final b = await testBackend(user: verifiedUser());
    whenCalling(Invocation.method(#signInWithEmailAndPassword, null))
        .on(b.auth)
        .thenThrow(FirebaseAuthException(code: 'operation-not-allowed'));
    await pumpOneVault(tester, b);
    await tester.ensureVisible(find.text('Sign in with email'));
    await tester.tap(find.text('Sign in with email'));
    await settle(tester);
    await _submitLogin(tester);
    expect(_location(tester), '/login');
    expect(
      find.byKey(const Key('setup-emailPasswordDisabled')),
      findsOneWidget,
    );
    expect(
      find.textContaining('Authentication › Sign-in method'),
      findsOneWidget,
    );
    expect(
      find.textContaining('firebase_auth/operation-not-allowed'),
      findsOneWidget,
    );
    // Still usable: the form is there and nothing was signed in.
    expect(find.byKey(const Key('login-submit')), findsOneWidget);
    expect(b.auth.currentUser, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('disabled Email/Password on registration shows the same steps', (
    tester,
  ) async {
    setViewport(tester, a16Size);
    final b = await testBackend();
    whenCalling(Invocation.method(#createUserWithEmailAndPassword, null))
        .on(b.auth)
        .thenThrow(FirebaseAuthException(code: 'operation-not-allowed'));
    await pumpOneVault(tester, b);
    await tester.ensureVisible(find.text('Sign in with email'));
    await tester.tap(find.text('Sign in with email'));
    await settle(tester);
    await tester.tap(find.text('Create account'));
    await settle(tester);
    final fields = find.byType(EditableText);
    await tester.enterText(fields.at(0), 'New Person');
    await tester.enterText(fields.at(1), 'new@example.com');
    await tester.enterText(fields.at(2), 'password12');
    await tester.enterText(fields.at(3), 'password12');
    await tester.ensureVisible(find.byKey(const Key('register-submit')));
    await tester.tap(find.byKey(const Key('register-submit')));
    await settle(tester);
    expect(_location(tester), '/register');
    expect(
      find.byKey(const Key('setup-emailPasswordDisabled')),
      findsOneWidget,
    );
  });

  testWidgets('Google configuration error stays on the welcome screen', (
    tester,
  ) async {
    setViewport(tester, a16Size);
    final b = await testBackend();
    await pumpOneVault(
      tester,
      b,
      extra: [
        authRepositoryProvider.overrideWithValue(_MisconfiguredGoogle(b.auth)),
      ],
    );
    await tester.tap(find.text('Continue with Google'));
    await settle(tester);
    expect(_location(tester), '/welcome');
    expect(find.byKey(const Key('setup-googleNotConfigured')), findsOneWidget);
    // Persistent: still shown well after a snackbar would have gone.
    await tester.pump(const Duration(seconds: 10));
    await settle(tester);
    expect(find.byKey(const Key('setup-googleNotConfigured')), findsOneWidget);
    expect(find.text('Sign in with email'), findsOneWidget);
  });

  testWidgets('rules not deployed: splash explains it, retry and sign-out '
      'work without a redirect loop', (tester) async {
    setViewport(tester, smallSize);
    final b = await testBackend(user: verifiedUser(), signedIn: true);
    final profiles = _FailingProfiles(
      b.firestore,
      FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
    );
    await pumpOneVault(
      tester,
      b,
      extra: [profileRepositoryProvider.overrideWithValue(profiles)],
    );
    expect(_location(tester), '/splash');
    expect(find.byKey(const Key('setup-firestoreRulesDenied')), findsOneWidget);
    expect(
      find.textContaining('firebase deploy --only firestore:rules'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('profile-error-network')), findsNothing);
    final before = profiles.attempts;
    await tester.ensureVisible(find.text('Try again'));
    await tester.tap(find.text('Try again'));
    await settle(tester);
    expect(profiles.attempts, before + 1);
    expect(_location(tester), '/splash');
    await tester.ensureVisible(find.text('Sign out'));
    await tester.tap(find.text('Sign out'));
    await settle(tester);
    expect(_location(tester), '/welcome');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a connection failure keeps the connection message', (
    tester,
  ) async {
    setViewport(tester, a16Size);
    final b = await testBackend(user: verifiedUser(), signedIn: true);
    await pumpOneVault(
      tester,
      b,
      extra: [
        profileRepositoryProvider.overrideWithValue(
          _FailingProfiles(
            b.firestore,
            FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
          ),
        ),
      ],
    );
    expect(find.byKey(const Key('profile-error-network')), findsOneWidget);
    expect(find.textContaining('SETUP REQUIRED'), findsNothing);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('Firebase init failure shows setup steps (scale $scale)', (
      tester,
    ) async {
      setViewport(tester, smallSize, textScale: scale);
      await tester.pumpWidget(
        SetupRequiredApp(
          error: FirebaseException(plugin: 'core', code: 'not-initialized'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('setup-firebaseNotInitialized')),
        findsOneWidget,
      );
      expect(find.textContaining('flutterfire configure'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
