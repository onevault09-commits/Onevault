import '../../features/authentication/application/auth_providers.dart';

/// Route paths.
abstract final class Routes {
  static const splash = '/splash';
  static const welcome = '/welcome';
  static const login = '/login';
  static const register = '/register';
  static const resetPassword = '/reset-password';
  static const verifyEmail = '/verify-email';
  static const onboarding = '/onboarding';
  static const privacy = '/privacy';

  static const home = '/home';
  static const receipts = '/receipts';
  static const insights = '/insights';
  static const settings = '/settings';

  static const publicOnly = {welcome, login, register, resetPassword};

  /// Screens that only make sense in a particular session state; a ready
  /// session never stays on them (so Home never returns to onboarding).
  static const sessionGates = {splash, verifyEmail, onboarding};
  static const alwaysAllowed = {privacy};
}

/// Pure routing decision for a session state and the requested location.
/// Returns the location to redirect to, or null to allow navigation.
String? sessionRedirect(SessionStatus status, String location) {
  if (Routes.alwaysAllowed.contains(location)) return null;
  switch (status) {
    case SessionStatus.loading:
    case SessionStatus.preparingProfile:
    case SessionStatus.profileError:
      return location == Routes.splash ? null : Routes.splash;
    case SessionStatus.signedOut:
      return Routes.publicOnly.contains(location) ? null : Routes.welcome;
    case SessionStatus.unverified:
      return location == Routes.verifyEmail ? null : Routes.verifyEmail;
    case SessionStatus.onboarding:
      return location == Routes.onboarding ? null : Routes.onboarding;
    case SessionStatus.ready:
      if (Routes.publicOnly.contains(location) ||
          Routes.sessionGates.contains(location)) {
        return Routes.home;
      }
      return null;
  }
}
