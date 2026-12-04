import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onevault/app.dart';
import 'package:onevault/composition.dart';
import 'package:onevault/core/theme/ov_theme.dart';
import 'package:onevault/features/reminders/application/reminder_sync.dart';
import 'package:onevault/features/settings/data/local_settings.dart';
import 'package:onevault/shared/providers.dart';
import 'package:onevault/shared/session_cache.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';

import 'fake_notifications.dart';
import 'fake_session_cache.dart';

import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// Galaxy A16-class viewport (1080x2340 @ ~2.625 dpr => ~411x891 dp).
const a16Size = Size(411, 891);

/// Small-phone viewport used to catch overflow.
const smallSize = Size(360, 690);

Future<LocalSettings> memoryLocalSettings() async {
  SharedPreferencesAsyncPlatform.instance =
      InMemorySharedPreferencesAsync.empty();
  return LocalSettings.create();
}

void setViewport(WidgetTester tester, Size size, {double textScale = 1}) {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Pumps a single widget inside the OneVault theme.
Future<void> pumpThemed(
  WidgetTester tester,
  Widget child, {
  List<Override> overrides = const [],
  Brightness brightness = Brightness.dark,
}) async {
  final local = await memoryLocalSettings();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [localSettingsProvider.overrideWithValue(local), ...overrides],
      child: MaterialApp(theme: buildOvTheme(brightness), home: child),
    ),
  );
}

/// Fixed "now" for deterministic dates in widget tests.
final testNow = DateTime(2026, 9, 10, 8);

class TestBackend {
  TestBackend({
    required this.auth,
    required this.firestore,
    required this.local,
  });
  final MockFirebaseAuth auth;
  final FakeFirebaseFirestore firestore;
  final LocalSettings local;
  final notifications = FakeNotificationGateway();
  final sessionCache = FakeSessionCache();

  List<Override> get overrides => [
    firebaseAuthProvider.overrideWithValue(auth),
    firestoreProvider.overrideWithValue(firestore),
    localSettingsProvider.overrideWithValue(local),
    notificationGatewayProvider.overrideWithValue(notifications),
    sessionCacheProvider.overrideWithValue(sessionCache),
    clockProvider.overrideWithValue(() => testNow),
    ...compositionOverrides(),
  ];

  /// Seeds a completed profile for a signed-in, verified user.
  Future<void> seedProfile(String uid, {String currency = 'PKR'}) =>
      firestore.doc('users/$uid').set({
        'uid': uid,
        'displayName': 'Test User',
        'email': '$uid@example.com',
        'currencyPreference': currency,
        'reminderLeadDays': 3,
        'themePreference': 'dark',
        'aiEnabled': false,
        'notificationsEnabled': true,
        'onboardingCompleted': true,
        'defaultView': 'list',
      });
}

/// A signed-in, verified user with a completed profile.
Future<TestBackend> readyBackend() async {
  final b = await testBackend(
    user: MockUser(
      uid: 'u1',
      email: 'u1@example.com',
      displayName: 'Test User',
      isEmailVerified: true,
    ),
    signedIn: true,
  );
  await b.seedProfile('u1');
  await b.local.setBool('notifPrompted', true);
  return b;
}

Future<TestBackend> testBackend({
  MockUser? user,
  bool signedIn = false,
}) async => TestBackend(
  auth: MockFirebaseAuth(mockUser: user, signedIn: signedIn),
  firestore: FakeFirebaseFirestore(),
  local: await memoryLocalSettings(),
);

/// Pumps the full app with fake Firebase backends.
Future<void> pumpOneVault(
  WidgetTester tester,
  TestBackend backend, {
  List<Override> extra = const [],
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [...backend.overrides, ...extra],
      child: const OneVaultApp(),
    ),
  );
  await settle(tester);
}

/// pumpAndSettle with a bound, tolerant of the looping dots loader.
Future<void> settle(WidgetTester tester, {int frames = 30}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
