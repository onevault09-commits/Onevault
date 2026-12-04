import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/logger.dart';
import 'providers.dart';

/// The on-device Firestore cache, which is shared by every account that
/// signs in on this phone. Security rules are not applied to local cache
/// reads, so the cache is cleared whenever a session ends.
abstract interface class SessionCache {
  /// Whether this user still has writes that the server has not confirmed
  /// (e.g. made while offline). Waits up to [wait] for them to sync.
  Future<bool> hasUnsyncedWrites({Duration wait});

  /// Deletes all cached documents and any queued writes from the device.
  Future<void> clear();
}

class FirestoreSessionCache implements SessionCache {
  FirestoreSessionCache(this._db);

  final FirebaseFirestore _db;

  @override
  Future<bool> hasUnsyncedWrites({
    Duration wait = const Duration(seconds: 4),
  }) async {
    try {
      await _db.waitForPendingWrites().timeout(wait);
      return false;
    } on TimeoutException {
      return true;
    } catch (e) {
      // If Firestore cannot tell us, assume there may be unsynced work so the
      // user is asked rather than losing data silently.
      AppLog.warn('session', 'waitForPendingWrites failed', e);
      return true;
    }
  }

  @override
  Future<void> clear() async {
    try {
      // clearPersistence requires a stopped instance. terminate() stops it;
      // the plugin then starts a fresh instance on the next call.
      await _db.terminate();
      await _db.clearPersistence();
    } catch (e, st) {
      AppLog.error(
        'session',
        'clearing the local Firestore cache failed',
        e,
        st,
      );
    }
  }
}

final sessionCacheProvider = Provider<SessionCache>(
  (ref) => FirestoreSessionCache(ref.watch(firestoreProvider)),
);
