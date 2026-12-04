import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/logger.dart';
import '../../../shared/providers.dart';
import '../../../shared/session_cache.dart';
import '../data/auth_repository.dart';
import 'auth_providers.dart';

/// Hooks other features register to clean up device state on sign-out
/// (e.g. cancel scheduled reminders, forget Gmail authorization).
final signOutHooksProvider = Provider<List<Future<void> Function()>>(
  (ref) => [],
);

/// Application-level authentication use cases.
class AuthActions {
  AuthActions(this._ref);

  final Ref _ref;

  AuthRepository get _repo => _ref.read(authRepositoryProvider);

  Future<void> signInWithEmail(String email, String password) =>
      _repo.signInWithEmail(email, password);

  Future<void> signInWithGoogle() => _repo.signInWithGoogle();

  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async {
    await _repo.register(name: name, email: email, password: password);
    await _ref.read(resendCooldownProvider.notifier).start();
  }

  Future<void> resendVerification() async {
    final cooldown = _ref.read(resendCooldownProvider);
    if (cooldown > 0) return;
    await _repo.sendVerificationEmail();
    await _ref.read(resendCooldownProvider.notifier).start();
  }

  Future<bool> refreshVerification() async {
    final ok = await _repo.refreshVerification();
    if (ok) _ref.invalidate(profileBootstrapProvider);
    return ok;
  }

  Future<void> sendPasswordReset(String email) =>
      _repo.sendPasswordReset(email);

  /// Signs out and removes this account's data from the device.
  ///
  /// The on-device Firestore cache is shared by every account on the phone,
  /// so it is cleared on sign-out. Clearing also discards writes the server
  /// has not confirmed yet, so if any exist this throws
  /// [AppErrorCode.unsyncedChanges] and changes nothing, unless the user has
  /// explicitly chosen to discard them ([discardUnsynced]).
  Future<void> signOut({bool discardUnsynced = false}) async {
    final cache = _ref.read(sessionCacheProvider);
    if (!discardUnsynced &&
        _ref.read(currentUidProvider) != null &&
        await cache.hasUnsyncedWrites()) {
      throw const AppException(
        AppErrorCode.unsyncedChanges,
        'Some changes have not synced to your account yet. Signing out now '
        'would discard them. Connect to the internet and try again.',
      );
    }
    for (final hook in _ref.read(signOutHooksProvider)) {
      try {
        await hook();
      } catch (e) {
        AppLog.warn('auth', 'sign-out hook failed', e);
      }
    }
    await _repo.signOut();
    // Forget account-specific device state (Gmail connection, prompts,
    // reminder signature, this account's theme).
    await _ref.read(localSettingsProvider).clearAccountData();
    // Remove this account's cached documents (and any discarded queued
    // writes) so the next person on this phone cannot read them locally.
    await cache.clear();
  }
}

final authActionsProvider = Provider<AuthActions>(AuthActions.new);

/// Seconds remaining before another verification email may be sent.
/// Persisted so leaving and re-opening the screen does not reset it.
class ResendCooldown extends Notifier<int> {
  static const period = Duration(seconds: 60);
  static const _key = 'resendAt';
  Timer? _timer;

  @override
  int build() {
    // Reset when the signed-in account changes.
    ref.watch(sessionKeyProvider.select((k) => k.value?.uid));
    ref.onDispose(() => _timer?.cancel());
    final last = ref.read(localSettingsProvider).getInt(_key);
    final remaining = _remaining(last);
    if (remaining > 0) _tick();
    return remaining;
  }

  int _remaining(int? lastMs) {
    if (lastMs == null) return 0;
    final now = ref.read(clockProvider)().millisecondsSinceEpoch;
    final left = period.inSeconds - ((now - lastMs) ~/ 1000);
    return left.clamp(0, period.inSeconds);
  }

  Future<void> start() async {
    final now = ref.read(clockProvider)().millisecondsSinceEpoch;
    await ref.read(localSettingsProvider).setInt(_key, now);
    state = period.inSeconds;
    _tick();
  }

  void _tick() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      final left = _remaining(ref.read(localSettingsProvider).getInt(_key));
      state = left;
      if (left <= 0) t.cancel();
    });
  }
}

final resendCooldownProvider = NotifierProvider<ResendCooldown, int>(
  ResendCooldown.new,
);
