import 'package:firebase_core/firebase_core.dart';

import 'app_exception.dart';

/// A Firebase/Google configuration problem that only the project owner can
/// fix in a console or in the local project. Shown as a persistent,
/// step-by-step explanation instead of a generic error, so a misconfigured
/// project never looks like a network problem or an app bug.
enum SetupIssue {
  /// `Firebase.initializeApp` failed: the build has no valid client config.
  firebaseNotInitialized(
    'Firebase is not configured for this build',
    'OneVault could not start Firebase, so sign-in is unavailable. Nothing '
        'was sent or stored.',
    [
      'On the development machine run: flutterfire configure '
          '--project=onevault-d2973 --platforms=android',
      'This writes android/app/google-services.json and '
          'lib/firebase_options.dart (both stay out of git).',
      'Rebuild and reinstall the app.',
    ],
  ),

  /// Auth returned `operation-not-allowed` for email/password.
  emailPasswordDisabled(
    'Email sign-in is turned off for this Firebase project',
    'Firebase rejected the request because the Email/Password provider is '
        'not enabled. Your details were not saved.',
    [
      'Firebase Console › project onevault-d2973 › Authentication › '
          'Sign-in method.',
      'Enable “Email/Password” (leave “Email link” off) and save.',
      'Return here and try again. Continue with Google works independently '
          'if Google is enabled.',
    ],
  ),

  /// Google sign-in returned a client/provider configuration error, or
  /// Firebase refused the Google credential.
  googleNotConfigured(
    'Google sign-in is not set up for this build',
    'Google or Firebase rejected the sign-in configuration of this app.',
    [
      'Firebase Console › Authentication › Sign-in method: enable “Google” '
          'and choose a support email.',
      'Project settings › Your apps › Android (com.onevault.onevault): add '
          'the SHA-1 and SHA-256 of the key that signed this APK.',
      'Download the updated google-services.json (or re-run flutterfire '
          'configure), rebuild and reinstall.',
    ],
  ),

  /// Signed in, but Firestore denied the profile read/write.
  firestoreRulesDenied(
    'Cloud Firestore refused access to your account data',
    'You are signed in, but the project’s Firestore security rules do not '
        'allow OneVault to create your profile. This usually means the '
        'OneVault rules have not been deployed yet.',
    [
      'Firebase Console › Firestore Database: make sure the (default) '
          'database exists.',
      'Review firestore.rules in the project, then deploy them: firebase '
          'deploy --only firestore:rules --project onevault-d2973',
      'Return here and tap Try again.',
    ],
  ),

  /// The account's profile was written by an older, incompatible build.
  legacyData(
    'This account has data from an older OneVault build',
    'Your profile in Cloud Firestore was created by an earlier version of '
        'OneVault with a different format, so this version cannot use it. '
        'OneVault has not changed or deleted anything.',
    [
      'Firebase Console › Firestore Database › users › (your user ID): '
          'note or copy anything you want to keep, then delete that '
          'document and each subcollection under it (subscriptions, '
          'metadata, vault_items — deleting the document alone does not '
          'remove them). This is your decision; the app never deletes them. '
          'Details: docs/LEGACY_DATA.md.',
      'Deploy the current OneVault rules: firebase deploy --only '
          'firestore:rules --project onevault-d2973',
      'Return here and tap Try again — a fresh profile is created.',
    ],
  ),

  /// The `(default)` Firestore database does not exist.
  firestoreMissing(
    'The Cloud Firestore database has not been created',
    'You are signed in, but this Firebase project has no Firestore database '
        'to store your subscriptions in.',
    [
      'Firebase Console › Build › Firestore Database › Create database '
          '(production mode; the region cannot be changed later).',
      'Deploy the OneVault rules: firebase deploy --only firestore:rules '
          '--project onevault-d2973',
      'Return here and tap Try again.',
    ],
  );

  const SetupIssue(this.title, this.explanation, this.steps);

  final String title;
  final String explanation;
  final List<String> steps;

  /// Classifies a failure from loading or creating the signed-in user's
  /// profile. Returns null for failures that are not configuration
  /// problems (e.g. no connection), which keep their normal message.
  static SetupIssue? forProfileFailure(Object error) {
    if (error is AppException && error.code == AppErrorCode.incompatibleData) {
      return legacyData;
    }
    final cause = error is AppException ? error.cause ?? error : error;
    if (cause is FirebaseException) {
      final message = cause.message?.toLowerCase() ?? '';
      if (message.contains('database') && message.contains('does not exist')) {
        return firestoreMissing;
      }
      if (cause.code == 'permission-denied') return firestoreRulesDenied;
      if (cause.code == 'not-found') return firestoreMissing;
    }
    if (error is AppException && error.code == AppErrorCode.permissionDenied) {
      return firestoreRulesDenied;
    }
    return null;
  }

  /// Short technical detail for diagnosis (error code, never user data).
  static String? detailOf(Object? error) {
    final cause = error is AppException ? error.cause : error;
    if (cause == null) return null;
    if (cause is FirebaseException) return '${cause.plugin}/${cause.code}';
    final text = cause.toString();
    return text.length > 160 ? '${text.substring(0, 160)}…' : text;
  }
}
