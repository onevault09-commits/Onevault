import 'package:onevault/shared/session_cache.dart';

/// Stand-in for the on-device Firestore cache (fake_cloud_firestore has no
/// real persistence; the real one is covered by an integration test).
class FakeSessionCache implements SessionCache {
  /// Simulates writes the server has not confirmed (e.g. offline).
  bool unsynced = false;
  int clears = 0;
  int unsyncedChecks = 0;

  /// Optional probe recording whether a user was still signed in when the
  /// cache was cleared (it must be cleared after sign-out).
  bool Function()? signedIn;
  final signedInAtClear = <bool>[];

  @override
  Future<bool> hasUnsyncedWrites({
    Duration wait = const Duration(seconds: 4),
  }) async {
    unsyncedChecks++;
    return unsynced;
  }

  @override
  Future<void> clear() async {
    clears++;
    if (signedIn != null) signedInAtClear.add(signedIn!());
  }
}
