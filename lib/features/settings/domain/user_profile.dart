import '../../../core/constants/currencies.dart';

enum ThemePreference { system, dark, light }

enum DefaultView { list, compact }

/// User preferences stored at `users/{uid}`.
class UserProfile {
  const UserProfile({
    required this.uid,
    required this.displayName,
    required this.email,
    this.currencyPreference = Currencies.defaultCode,
    this.reminderLeadDays = 3,
    this.themePreference = ThemePreference.dark,
    this.aiEnabled = false,
    this.notificationsEnabled = true,
    this.onboardingCompleted = false,
    this.defaultView = DefaultView.list,
    this.createdAt,
    this.updatedAt,
  });

  final String uid;
  final String displayName;
  final String email;
  final String currencyPreference;

  /// Days before a renewal/trial end to remind. 0 = same day.
  final int reminderLeadDays;
  final ThemePreference themePreference;
  final bool aiEnabled;
  final bool notificationsEnabled;
  final bool onboardingCompleted;
  final DefaultView defaultView;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  static const reminderLeadMax = 30;

  /// Field names permitted by Firestore rules (kept in sync with
  /// firestore.rules `isValidProfile`).
  static const fields = {
    'uid',
    'displayName',
    'email',
    'currencyPreference',
    'reminderLeadDays',
    'themePreference',
    'aiEnabled',
    'notificationsEnabled',
    'onboardingCompleted',
    'defaultView',
    'createdAt',
    'updatedAt',
  };

  String get initials {
    final source = displayName.trim().isNotEmpty ? displayName : email;
    final parts = source
        .split(RegExp(r'[\s@._-]+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  /// Preference fields only (no identity or timestamps).
  Map<String, Object?> preferencesMap() => {
    'currencyPreference': currencyPreference,
    'reminderLeadDays': reminderLeadDays,
    'themePreference': themePreference.name,
    'aiEnabled': aiEnabled,
    'notificationsEnabled': notificationsEnabled,
    'onboardingCompleted': onboardingCompleted,
    'defaultView': defaultView.name,
  };

  /// Whether [m] has the shape this version writes (an older build's
  /// profile lacks these fields).
  static bool isCompatible(Map<String, Object?> m) =>
      m['uid'] is String && m['onboardingCompleted'] is bool;

  static UserProfile fromMap(String uid, Map<String, Object?> m) {
    T enumOr<T extends Enum>(List<T> values, Object? v, T fallback) =>
        values.where((e) => e.name == v).firstOrNull ?? fallback;
    final lead = m['reminderLeadDays'];
    return UserProfile(
      uid: uid,
      displayName: (m['displayName'] as String?) ?? '',
      email: (m['email'] as String?) ?? '',
      currencyPreference:
          (m['currencyPreference'] as String?) ?? Currencies.defaultCode,
      reminderLeadDays: lead is int ? lead.clamp(0, reminderLeadMax) : 3,
      themePreference: enumOr(
        ThemePreference.values,
        m['themePreference'],
        ThemePreference.dark,
      ),
      aiEnabled: m['aiEnabled'] == true,
      notificationsEnabled: m['notificationsEnabled'] != false,
      onboardingCompleted: m['onboardingCompleted'] == true,
      defaultView: enumOr(
        DefaultView.values,
        m['defaultView'],
        DefaultView.list,
      ),
      createdAt: _date(m['createdAt']),
      updatedAt: _date(m['updatedAt']),
    );
  }

  /// Timestamps are converted to [DateTime] by the data layer.
  static DateTime? _date(Object? v) => v is DateTime ? v : null;

  UserProfile copyWith({
    String? currencyPreference,
    int? reminderLeadDays,
    ThemePreference? themePreference,
    bool? aiEnabled,
    bool? notificationsEnabled,
    bool? onboardingCompleted,
    DefaultView? defaultView,
  }) => UserProfile(
    uid: uid,
    displayName: displayName,
    email: email,
    currencyPreference: currencyPreference ?? this.currencyPreference,
    reminderLeadDays: reminderLeadDays ?? this.reminderLeadDays,
    themePreference: themePreference ?? this.themePreference,
    aiEnabled: aiEnabled ?? this.aiEnabled,
    notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
    onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
    defaultView: defaultView ?? this.defaultView,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );
}
