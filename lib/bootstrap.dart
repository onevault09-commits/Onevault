import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import 'composition.dart';
import 'core/config/app_config.dart';
import 'core/utils/logger.dart';
import 'features/reminders/application/reminder_sync.dart';
import 'features/settings/data/local_settings.dart';
import 'firebase_options.dart';
import 'shared/providers.dart';

/// Composition root: initialises infrastructure and returns provider
/// overrides. Called once from `main()` before `runApp`.
Future<List<Override>> bootstrap() async {
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e, st) {
    AppLog.error('bootstrap', 'Firebase initialisation failed', e, st);
    throw FirebaseInitFailure(e);
  }

  if (AppConfig.useFirebaseEmulators) {
    AppLog.warn(
      'bootstrap',
      'Using Firebase emulators at ${AppConfig.emulatorHost}',
    );
    await FirebaseAuth.instance.useAuthEmulator(
      AppConfig.emulatorHost,
      AppConfig.authEmulatorPort,
    );
    FirebaseFirestore.instance.useFirestoreEmulator(
      AppConfig.emulatorHost,
      AppConfig.firestoreEmulatorPort,
    );
  }

  // Offline persistence keeps the ledger usable without a connection.
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
    cacheSizeBytes: 40 * 1024 * 1024,
  );

  await refreshLocalTimeZone();
  final local = await LocalSettings.create();
  return [
    localSettingsProvider.overrideWithValue(local),
    ...compositionOverrides(),
  ];
}

/// Firebase could not start (missing or invalid client configuration).
class FirebaseInitFailure implements Exception {
  const FirebaseInitFailure(this.cause);
  final Object cause;

  @override
  String toString() => 'FirebaseInitFailure: $cause';
}

/// Installs global error handlers. Must run before anything that can throw.
void installErrorHandlers() {
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    AppLog.error(
      'flutter',
      'Unhandled framework error',
      details.exception,
      details.stack,
    );
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    AppLog.error('platform', 'Unhandled async error', error, stack);
    return true;
  };
}
