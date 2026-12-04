import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/logger.dart';
import '../../../shared/providers.dart';
import '../../authentication/application/auth_providers.dart';
import 'receipt_import.dart';

/// What the app should do with a recovered capture.
sealed class RecoveryEvent {
  const RecoveryEvent();
}

/// Open the normal review screen for this processed photo.
class RecoveryReady extends RecoveryEvent {
  const RecoveryReady(this.import);
  final ReceiptImport import;
}

/// Tell the user the photo could not be used.
class RecoveryFailed extends RecoveryEvent {
  const RecoveryFailed(this.message);
  final String message;
}

/// Recovers a receipt photo lost when Android closed OneVault while the
/// camera app was open, and hands it to the existing review workflow.
///
/// Rules:
/// - Checked once per app launch (the platform also returns it only once).
/// - Delivered only to the session restored at launch: if the app starts
///   signed out or unverified, the photo is discarded, never shown to the
///   next person who signs in.
/// - The same file is never offered twice (fingerprint kept on the device).
/// - Nothing is saved: the user reviews and confirms as usual.
class LostCaptureRecovery extends Notifier<RecoveryEvent?> {
  static const _handledKey = 'lostCaptureHandled';
  bool _checked = false;
  PickedReceipt? _pending;

  @override
  RecoveryEvent? build() => null;

  /// Asks the platform for a lost capture (once per launch).
  Future<void> check() async {
    if (_checked) return;
    _checked = true;
    final result = await ref.read(receiptPickerProvider).recoverLost();
    switch (result) {
      case NoLostCapture():
        return;
      case LostCaptureError(:final message):
        state = RecoveryFailed(message);
      case LostCaptureFound(:final picked):
        final fingerprint = _fingerprint(picked);
        final local = ref.read(localSettingsProvider);
        if (fingerprint != null &&
            local.getString(_handledKey) == fingerprint) {
          AppLog.info('receipts', 'lost capture already handled; ignoring');
          return;
        }
        _pending = picked;
        await onSession(ref.read(sessionStatusProvider));
    }
  }

  /// Delivers or discards the pending photo once the session is known.
  Future<void> onSession(SessionStatus status) async {
    final picked = _pending;
    if (picked == null) return;
    switch (status) {
      case SessionStatus.loading:
      case SessionStatus.preparingProfile:
      case SessionStatus.onboarding:
        return; // wait
      case SessionStatus.signedOut:
      case SessionStatus.unverified:
      case SessionStatus.profileError:
        // Not the signed-in user who took the photo: drop it.
        _pending = null;
        AppLog.info('receipts', 'lost capture discarded (no restored session)');
        return;
      case SessionStatus.ready:
        _pending = null;
        // Record first, so a crash while processing never loops.
        final fingerprint = _fingerprint(picked);
        if (fingerprint != null) {
          await ref
              .read(localSettingsProvider)
              .setString(_handledKey, fingerprint);
        }
        try {
          final import = await ref.read(receiptActionsProvider).process(picked);
          state = RecoveryReady(import);
        } on AppException catch (e) {
          state = RecoveryFailed(
            'Your recovered photo could not be used. ${e.message}',
          );
        } catch (e, st) {
          AppLog.error('receipts', 'recovered photo processing failed', e, st);
          state = const RecoveryFailed(
            'Your recovered photo could not be used.',
          );
        }
    }
  }

  /// Marks the current event as shown.
  void consumed() => state = null;

  String? _fingerprint(PickedReceipt p) {
    try {
      final stat = p.file.statSync();
      return '${p.file.path}|${stat.size}|${stat.modified.millisecondsSinceEpoch}';
    } catch (_) {
      return null;
    }
  }
}

final lostCaptureRecoveryProvider =
    NotifierProvider<LostCaptureRecovery, RecoveryEvent?>(
      LostCaptureRecovery.new,
    );
