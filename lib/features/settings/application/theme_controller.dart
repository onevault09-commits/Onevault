import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/providers.dart';
import '../../authentication/application/auth_providers.dart';
import '../domain/user_profile.dart';

/// Theme preference.
///
/// The theme belongs to an account. While nobody is signed in, or while the
/// next person's profile is loading, the default (Dark) is shown; another
/// account's theme is never applied. On a cold
/// start the saved theme is used immediately (no flash) because it can only
/// belong to the account being restored: sign-out clears it.
class ThemeController extends Notifier<ThemePreference> {
  /// Theme shown when no account's preference applies (also the default
  /// for new accounts until they choose in onboarding).
  static const fallback = ThemePreference.dark;

  @override
  ThemePreference build() {
    final session = ref.watch(sessionKeyProvider);
    final local = ref.read(localSettingsProvider);
    ref.listen(profileProvider, (prev, next) {
      final profile = next.value;
      final uid = ref.read(sessionKeyProvider).value?.uid;
      // Ignore a profile that is not the current account's (e.g. a stale
      // value while switching users).
      if (profile == null || uid == null || profile.uid != uid) return;
      if (profile.themePreference != state) state = profile.themePreference;
      local.setTheme(profile.themePreference, ownerUid: uid);
    });

    if (session.isLoading && !session.hasValue) {
      // Restoring a session: the saved theme, if it has an owner, belongs to
      // the account being restored.
      return local.themeOwner != null ? local.theme : fallback;
    }
    final uid = session.value?.uid;
    if (uid == null) return fallback;
    if (local.themeOwner == uid) return local.theme;
    final profile = ref.read(profileProvider).value;
    if (profile != null && profile.uid == uid) return profile.themePreference;
    return fallback;
  }

  /// Applies [t] and saves it to the signed-in account; if the server rejects the change it is
  /// rolled back here and the error is rethrown so the screen can explain
  /// it (instead of the theme silently snapping back).
  Future<void> set(ThemePreference t) async {
    final previous = state;
    final uid = ref.read(currentUidProvider);
    final local = ref.read(localSettingsProvider);
    state = t;
    if (uid == null) return; // theme belongs to an account
    await local.setTheme(t, ownerUid: uid);
    try {
      await ref.read(profileRepositoryProvider).updatePreferences(uid, {
        'themePreference': t.name,
      });
    } catch (_) {
      state = previous;
      await local.setTheme(previous, ownerUid: uid);
      rethrow;
    }
  }
}

final themeControllerProvider =
    NotifierProvider<ThemeController, ThemePreference>(ThemeController.new);

final themeModeProvider = Provider<ThemeMode>((ref) {
  return switch (ref.watch(themeControllerProvider)) {
    ThemePreference.system => ThemeMode.system,
    ThemePreference.dark => ThemeMode.dark,
    ThemePreference.light => ThemeMode.light,
  };
});

/// Updates profile preferences for the signed-in user.
class ProfileActions {
  ProfileActions(this._ref);
  final Ref _ref;

  Future<bool> update(Map<String, Object?> prefs) async {
    final uid = _ref.read(currentUidProvider);
    if (uid == null) return false;
    return _ref.read(profileRepositoryProvider).updatePreferences(uid, prefs);
  }
}

final profileActionsProvider = Provider<ProfileActions>(ProfileActions.new);
