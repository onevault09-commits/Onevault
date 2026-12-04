import 'package:shared_preferences/shared_preferences.dart';

import '../domain/user_profile.dart';

/// Device-local settings that must be available before the first frame
/// (theme) or that are device-specific (Gmail connection, permissions).
class LocalSettings {
  LocalSettings(this._prefs);

  final SharedPreferencesWithCache _prefs;

  static const _theme = 'theme';
  static const _themeOwner = 'themeOwner';
  static const allowList = {
    _theme,
    _themeOwner,
    'resendAt',
    'gmailEmail',
    'gmailLastScan',
    'gmailDismissed',
    'notifPrompted',
    'remindersSignature',
    'lostCaptureHandled',
  };

  static Future<LocalSettings> create() async => LocalSettings(
    await SharedPreferencesWithCache.create(
      cacheOptions: const SharedPreferencesWithCacheOptions(
        allowList: allowList,
      ),
    ),
  );

  ThemePreference get theme =>
      ThemePreference.values
          .where((t) => t.name == _prefs.getString(_theme))
          .firstOrNull ??
      ThemePreference.dark;

  /// The account whose saved theme is stored, if any.
  String? get themeOwner => _prefs.getString(_themeOwner);

  /// Saves [t] for [ownerUid] (null when no one is signed in).
  Future<void> setTheme(ThemePreference t, {String? ownerUid}) async {
    await _prefs.setString(_theme, t.name);
    if (ownerUid == null) {
      await _prefs.remove(_themeOwner);
    } else {
      await _prefs.setString(_themeOwner, ownerUid);
    }
  }

  String? getString(String key) => _prefs.getString(key);
  int? getInt(String key) => _prefs.getInt(key);
  List<String>? getStringList(String key) => _prefs.getStringList(key);
  bool? getBool(String key) => _prefs.getBool(key);

  Future<void> setString(String key, String v) => _prefs.setString(key, v);
  Future<void> setInt(String key, int v) => _prefs.setInt(key, v);
  Future<void> setBool(String key, bool v) => _prefs.setBool(key, v);
  Future<void> setStringList(String key, List<String> v) =>
      _prefs.setStringList(key, v);
  Future<void> remove(String key) => _prefs.remove(key);

  /// Clears everything tied to the signed-in account, including its theme,
  /// so the next person sees the default theme until their own profile
  /// loads.
  Future<void> clearAccountData() async {
    for (final k in allowList) {
      await _prefs.remove(k);
    }
  }
}
