import 'package:flutter_test/flutter_test.dart';
import 'package:onevault/core/routing/routes.dart';
import 'package:onevault/features/authentication/application/auth_providers.dart';

void main() {
  group('sessionRedirect', () {
    test('loading states hold on splash', () {
      for (final s in [
        SessionStatus.loading,
        SessionStatus.preparingProfile,
        SessionStatus.profileError,
      ]) {
        expect(sessionRedirect(s, Routes.home), Routes.splash);
        expect(sessionRedirect(s, Routes.splash), isNull);
      }
    });

    test('signed-out users can only reach public routes', () {
      const s = SessionStatus.signedOut;
      expect(sessionRedirect(s, Routes.home), Routes.welcome);
      expect(sessionRedirect(s, Routes.settings), Routes.welcome);
      expect(sessionRedirect(s, Routes.splash), Routes.welcome);
      expect(sessionRedirect(s, Routes.login), isNull);
      expect(sessionRedirect(s, Routes.register), isNull);
      expect(sessionRedirect(s, Routes.resetPassword), isNull);
      expect(sessionRedirect(s, Routes.privacy), isNull);
    });

    test('unverified users are blocked from protected routes', () {
      const s = SessionStatus.unverified;
      expect(sessionRedirect(s, Routes.home), Routes.verifyEmail);
      expect(sessionRedirect(s, Routes.receipts), Routes.verifyEmail);
      expect(sessionRedirect(s, Routes.onboarding), Routes.verifyEmail);
      expect(sessionRedirect(s, '/subscriptions/new'), Routes.verifyEmail);
      expect(sessionRedirect(s, Routes.verifyEmail), isNull);
    });

    test('onboarding is required before the app', () {
      const s = SessionStatus.onboarding;
      expect(sessionRedirect(s, Routes.home), Routes.onboarding);
      expect(sessionRedirect(s, Routes.onboarding), isNull);
    });

    test('ready users leave auth screens and reach the app', () {
      const s = SessionStatus.ready;
      expect(sessionRedirect(s, Routes.login), Routes.home);
      expect(sessionRedirect(s, Routes.welcome), Routes.home);
      expect(sessionRedirect(s, Routes.splash), Routes.home);
      expect(sessionRedirect(s, Routes.verifyEmail), Routes.home);
      expect(sessionRedirect(s, Routes.home), isNull);
      expect(sessionRedirect(s, Routes.settings), isNull);
    });
  });
}
