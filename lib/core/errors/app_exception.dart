import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';

/// Stable failure categories that the UI can switch on.
enum AppErrorCode {
  invalidCredentials,
  emailInUse,
  weakPassword,
  invalidEmail,
  userDisabled,
  tooManyRequests,
  network,
  requiresRecentLogin,
  cancelled,
  permissionDenied,
  notFound,
  validation,
  unavailable,
  quotaExceeded,
  notConfigured,

  /// Signing out would discard changes not yet synced to the server.
  unsyncedChanges,

  /// Stored data was written by an older, incompatible build.
  incompatibleData,
  unknown,
}

/// A failure translated at a data boundary into a stable code and a
/// user-presentable message. The original cause is kept for logging only.
class AppException implements Exception {
  const AppException(this.code, this.message, {this.cause});

  final AppErrorCode code;
  final String message;
  final Object? cause;

  @override
  String toString() => 'AppException(${code.name}): $message';

  /// Converts any thrown object into an [AppException].
  static AppException from(Object error) {
    if (error is AppException) return error;
    if (error is FirebaseAuthException) return _auth(error);
    if (error is FirebaseException) return _firebase(error);
    if (error is TimeoutException) {
      return AppException(
        AppErrorCode.network,
        'The request timed out. Check your connection and try again.',
        cause: error,
      );
    }
    return AppException(
      AppErrorCode.unknown,
      'Something went wrong. Please try again.',
      cause: error,
    );
  }

  static AppException _auth(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
      case 'INVALID_LOGIN_CREDENTIALS':
        return AppException(
          AppErrorCode.invalidCredentials,
          'Incorrect email or password.',
          cause: e,
        );
      case 'email-already-in-use':
        return AppException(
          AppErrorCode.emailInUse,
          'An account already exists for this email. Sign in instead.',
          cause: e,
        );
      case 'account-exists-with-different-credential':
        return AppException(
          AppErrorCode.emailInUse,
          'This email is registered with a different sign-in method.',
          cause: e,
        );
      case 'weak-password':
      case 'password-does-not-meet-requirements':
        return AppException(
          AppErrorCode.weakPassword,
          'Choose a stronger password (at least 8 characters).',
          cause: e,
        );
      case 'invalid-email':
        return AppException(
          AppErrorCode.invalidEmail,
          'Enter a valid email address.',
          cause: e,
        );
      case 'user-disabled':
        return AppException(
          AppErrorCode.userDisabled,
          'This account has been disabled.',
          cause: e,
        );
      case 'too-many-requests':
        return AppException(
          AppErrorCode.tooManyRequests,
          'Too many attempts. Wait a moment and try again.',
          cause: e,
        );
      case 'network-request-failed':
        return AppException(
          AppErrorCode.network,
          'No connection. Check your network and try again.',
          cause: e,
        );
      case 'requires-recent-login':
      case 'user-mismatch':
      case 'user-token-expired':
        return AppException(
          AppErrorCode.requiresRecentLogin,
          'Please confirm your identity again to continue.',
          cause: e,
        );
      case 'operation-not-allowed':
        return AppException(
          AppErrorCode.notConfigured,
          'This sign-in method is not enabled for OneVault yet.',
          cause: e,
        );
      default:
        return AppException(
          AppErrorCode.unknown,
          'Authentication failed. Please try again.',
          cause: e,
        );
    }
  }

  static AppException _firebase(FirebaseException e) {
    switch (e.code) {
      case 'permission-denied':
        return AppException(
          AppErrorCode.permissionDenied,
          'Firebase refused this. The project’s Firestore security rules '
          'do not match this version of OneVault — deploy the OneVault rules '
          '(see setup) and try again.',
          cause: e,
        );
      case 'not-found':
        return AppException(
          AppErrorCode.notFound,
          'That record no longer exists.',
          cause: e,
        );
      case 'unavailable':
      case 'deadline-exceeded':
        return AppException(
          AppErrorCode.unavailable,
          'Service unavailable. Your changes will sync when back online.',
          cause: e,
        );
      case 'resource-exhausted':
        return AppException(
          AppErrorCode.quotaExceeded,
          'Usage limit reached. Please try again later.',
          cause: e,
        );
      case 'invalid-argument':
      case 'failed-precondition':
        return AppException(
          AppErrorCode.validation,
          'The data could not be saved because it is invalid.',
          cause: e,
        );
      default:
        return AppException(
          AppErrorCode.unknown,
          'Something went wrong. Please try again.',
          cause: e,
        );
    }
  }
}
