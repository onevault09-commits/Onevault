import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/logger.dart';
import '../../../shared/providers.dart';
import '../../../shared/session_cache.dart';
import '../../authentication/application/auth_providers.dart';
import '../../gmail/application/gmail_controller.dart';
import '../../receipts/application/receipt_import.dart';
import '../../reminders/application/reminder_sync.dart';
import '../../subscriptions/application/ledger_providers.dart';

/// Progress of an account deletion, for the UI.
enum DeletionStep {
  confirmingIdentity('Confirming it’s you'),
  revokingGmail('Revoking Gmail access'),
  deletingSubscriptions('Deleting subscriptions and history'),
  deletingReceipts('Deleting receipts'),
  deletingProfile('Deleting profile'),
  deletingLogin('Deleting your login'),
  cleaningDevice('Removing data from this phone'),
  done('Done');

  const DeletionStep(this.label);
  final String label;
}

/// Permanently deletes the signed-in account (see docs/SETUP.md, account deletion).
///
/// Firestore does not delete subcollections with their parent, so every
/// subscription (with its history), receipt and the profile are deleted
/// explicitly before the Firebase login. Order matters:
/// 1. Re-authenticate first: if it fails, nothing has been deleted.
/// 2. Data deletion is resumable (subscriptions are frozen with
///    `pendingDeletion` before their history is removed), so after a
///    partial failure the user simply tries again.
/// 3. The login is deleted last. If that fails after the data is gone, the
///    user is signed out and told to sign in again to finish.
class AccountDeletion {
  AccountDeletion(this._ref);
  final Ref _ref;

  Future<void> run({
    String? password,
    void Function(DeletionStep)? onStep,
  }) async {
    final uid = _ref.read(currentUidProvider);
    if (uid == null) {
      throw const AppException(
        AppErrorCode.permissionDenied,
        'You are signed out.',
      );
    }
    final auth = _ref.read(authRepositoryProvider);

    onStep?.call(DeletionStep.confirmingIdentity);
    await auth.reauthenticate(
      password: password,
    ); // throws; nothing deleted yet

    onStep?.call(DeletionStep.revokingGmail);
    try {
      await _ref.read(gmailControllerProvider.notifier).revokeForSignOut();
    } catch (e) {
      AppLog.warn('delete', 'Gmail revoke failed', e);
    }

    try {
      onStep?.call(DeletionStep.deletingSubscriptions);
      await _ref.read(subscriptionRepositoryProvider).deleteAll(uid);
      onStep?.call(DeletionStep.deletingReceipts);
      await _ref.read(receiptRepositoryProvider).deleteAll(uid);
      onStep?.call(DeletionStep.deletingProfile);
      await _ref.read(profileRepositoryProvider).delete(uid);
    } catch (e, st) {
      AppLog.error('delete', 'data deletion incomplete', e, st);
      throw const AppException(
        AppErrorCode.unavailable,
        'Some of your data could not be deleted. Your login was kept so you '
        'can try again; already-deleted items stay deleted.',
      );
    }

    onStep?.call(DeletionStep.deletingLogin);
    try {
      await auth.deleteFirebaseUser();
    } on AppException catch (e) {
      AppLog.error('delete', 'login deletion failed (${e.code.name})', e);
      await _cleanDevice();
      await auth.signOut();
      throw const AppException(
        AppErrorCode.requiresRecentLogin,
        'Your data was deleted, but your login could not be removed. Sign in '
        'again and choose Delete account to finish.',
      );
    }

    onStep?.call(DeletionStep.cleaningDevice);
    await _cleanDevice();
    onStep?.call(DeletionStep.done);
  }

  Future<void> _cleanDevice() async {
    Future<void> attempt(String what, Future<void> Function() f) async {
      try {
        await f();
      } catch (e) {
        AppLog.warn('delete', '$what cleanup failed', e);
      }
    }

    await attempt(
      'receipt files',
      () => _ref.read(receiptFilesProvider).deleteAll(),
    );
    await attempt(
      'reminders',
      () => _ref.read(reminderSyncProvider).clearAll(),
    );
    await attempt(
      'settings',
      () => _ref.read(localSettingsProvider).clearAccountData(),
    );
    await attempt('cache', () => _ref.read(sessionCacheProvider).clear());
  }
}

final accountDeletionProvider = Provider<AccountDeletion>(AccountDeletion.new);
