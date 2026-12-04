import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/settings/data/local_settings.dart';

/// Infrastructure providers. Real instances are injected in `bootstrap()`
/// via overrides; tests override them with fakes or emulator-backed
/// instances.
final firebaseAuthProvider = Provider<FirebaseAuth>(
  (ref) => FirebaseAuth.instance,
);

final firestoreProvider = Provider<FirebaseFirestore>(
  (ref) => FirebaseFirestore.instance,
);

final localSettingsProvider = Provider<LocalSettings>(
  (ref) => throw UnimplementedError('localSettingsProvider must be overridden'),
);

/// Injectable clock so date logic is testable.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Retry policy for Firestore-backed stream providers: none. Firestore
/// listeners already reconnect by themselves; Riverpod's automatic retry
/// would instead keep a permanent failure (e.g. permission denied) in a
/// loading state forever, so the user never sees what went wrong.
Duration? noAutomaticRetry(int retryCount, Object error) => null;
