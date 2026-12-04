import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/logger.dart';
import '../../../shared/google_sign_in_init.dart';

/// Wraps Firebase Authentication and Google sign-in.
///
/// Google sign-in here requests identity only (openid/email/profile). Gmail
/// access is a separate, explicit authorization in the Gmail feature.
class AuthRepository {
  AuthRepository(this._auth, this._google);

  final FirebaseAuth _auth;
  final GoogleSignIn _google;

  User? get currentUser => _auth.currentUser;

  /// Emits on sign-in/out and on profile changes such as a reload that flips
  /// `emailVerified`.
  Stream<User?> userChanges() => _auth.userChanges();

  /// Whether this user may enter protected screens.
  static bool isVerified(User user) =>
      user.emailVerified ||
      user.providerData.any((p) => p.providerId == 'google.com');

  static bool usesPassword(User user) =>
      user.providerData.any((p) => p.providerId == 'password');

  Future<void> _ensureGoogle() => ensureGoogleSignInInitialized(_google);

  Future<void> signInWithEmail(String email, String password) => _guard(
    () => _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    ),
  );

  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) => _guard(() async {
    final cred = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = cred.user;
    if (user == null) return;
    if (name.trim().isNotEmpty) {
      await user.updateDisplayName(name.trim());
    }
    await user.sendEmailVerification();
  });

  Future<void> sendVerificationEmail() => _guard(() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AppException(AppErrorCode.notFound, 'You are signed out.');
    }
    await user.sendEmailVerification();
  });

  /// Reloads the user from Firebase (after returning from the email app) and
  /// refreshes the ID token so Firestore rules see `email_verified`.
  Future<bool> refreshVerification() => _guard(() async {
    final user = _auth.currentUser;
    if (user == null) return false;
    await user.reload();
    final fresh = _auth.currentUser;
    if (fresh != null && isVerified(fresh)) {
      await fresh.getIdToken(true);
      return true;
    }
    return false;
  });

  /// Sends a reset link. Errors about unknown accounts are swallowed so the
  /// UI does not reveal which emails are registered.
  Future<void> sendPasswordReset(String email) => _guard(() async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found') return;
      rethrow;
    }
  });

  Future<void> signInWithGoogle() => _guard(() async {
    await _ensureGoogle();
    final GoogleSignInAccount account;
    try {
      account = await _google.authenticate();
    } on GoogleSignInException catch (e) {
      throw _googleError(e);
    }
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw const AppException(
        AppErrorCode.notConfigured,
        'Google sign-in is not configured for this build.',
      );
    }
    await _auth.signInWithCredential(
      GoogleAuthProvider.credential(idToken: idToken),
    );
  });

  /// Re-authenticates before sensitive operations (account deletion).
  Future<void> reauthenticate({String? password}) => _guard(() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AppException(AppErrorCode.notFound, 'You are signed out.');
    }
    if (usesPassword(user)) {
      if (password == null || password.isEmpty) {
        throw const AppException(
          AppErrorCode.validation,
          'Enter your password to continue.',
        );
      }
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: user.email!, password: password),
      );
      return;
    }
    await _ensureGoogle();
    try {
      final account = await _google.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        throw const AppException(
          AppErrorCode.notConfigured,
          'Google re-authentication failed.',
        );
      }
      await user.reauthenticateWithCredential(
        GoogleAuthProvider.credential(idToken: idToken),
      );
    } on GoogleSignInException catch (e) {
      throw _googleError(e);
    }
  });

  Future<void> deleteFirebaseUser() => _guard(() async {
    await _auth.currentUser?.delete();
    await _signOutGoogleQuietly();
  });

  Future<void> signOut() async {
    await _signOutGoogleQuietly();
    await _auth.signOut();
  }

  Future<void> _signOutGoogleQuietly() async {
    try {
      if (googleSignInStarted(_google)) await _google.signOut();
    } catch (e) {
      AppLog.warn('auth', 'Google sign-out failed', e);
    }
  }

  AppException _googleError(GoogleSignInException e) {
    switch (e.code) {
      case GoogleSignInExceptionCode.canceled:
        return AppException(
          AppErrorCode.cancelled,
          'Google sign-in was cancelled.',
          cause: e,
        );
      case GoogleSignInExceptionCode.clientConfigurationError:
      case GoogleSignInExceptionCode.providerConfigurationError:
        return AppException(
          AppErrorCode.notConfigured,
          'Google sign-in is not configured correctly for this build.',
          cause: e,
        );
      default:
        return AppException(
          AppErrorCode.unknown,
          'Google sign-in failed. Please try again.',
          cause: e,
        );
    }
  }

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } catch (e, st) {
      final mapped = AppException.from(e);
      if (mapped.code != AppErrorCode.cancelled) {
        AppLog.error(
          'auth',
          'auth operation failed (${mapped.code.name})',
          e,
          st,
        );
      }
      throw mapped;
    }
  }
}
