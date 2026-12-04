import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/firestore_utils.dart';
import '../../../core/utils/logger.dart';
import '../domain/user_profile.dart';

/// Reads and writes `users/{uid}`.
class ProfileRepository {
  ProfileRepository(this._db);

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> doc(String uid) =>
      _db.collection('users').doc(uid);

  /// Live profile. `onboardingCompleted` is reported as the server last
  /// confirmed it: a local write that has not been accepted yet (or that
  /// the server rejects and rolls back) never moves the app to Home and
  /// back again. Other preferences apply immediately.
  Stream<UserProfile?> watch(String uid) {
    bool? confirmedOnboarding;
    return doc(uid).snapshots(includeMetadataChanges: true).map((s) {
      if (!s.exists) return null;
      final data = decodeTimestamps(s.data()!);
      if (!s.metadata.hasPendingWrites) {
        confirmedOnboarding = data['onboardingCompleted'] == true;
      }
      return UserProfile.fromMap(
        uid,
        data,
      ).copyWith(onboardingCompleted: confirmedOnboarding ?? false);
    });
  }

  /// Creates the profile once. Existing preferences are never overwritten:
  /// the transaction only writes when the document does not exist.
  /// Returns true when a new profile was created.
  Future<bool> ensureProfile(User user, {UserProfile? defaults}) async {
    final ref = doc(user.uid);
    try {
      return await _db.runTransaction((tx) async {
        final snap = await tx.get(ref);
        if (snap.exists) {
          // A profile from an older, incompatible build (different shape)
          // must not be treated as a fresh account: it is reported and
          // left untouched for the owner to decide about.
          if (!UserProfile.isCompatible(snap.data() ?? const {})) {
            throw const AppException(
              AppErrorCode.incompatibleData,
              'This account has data from an older version of OneVault.',
            );
          }
          return false;
        }
        final base =
            defaults ??
            UserProfile(
              uid: user.uid,
              displayName: user.displayName ?? '',
              email: user.email ?? '',
            );
        tx.set(ref, {
          'uid': user.uid,
          'displayName': _clip(user.displayName ?? '', 80),
          'email': user.email ?? '',
          ...base.preferencesMap(),
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        return true;
      });
    } catch (e, st) {
      AppLog.error('profile', 'ensureProfile failed', e, st);
      throw AppException.from(e);
    }
  }

  /// Updates preference fields only.
  Future<bool> updatePreferences(String uid, Map<String, Object?> prefs) async {
    final allowed = prefs.keys.every(
      (k) => UserProfile.fields.contains(k) && !_identity.contains(k),
    );
    if (!allowed) {
      throw const AppException(AppErrorCode.validation, 'Invalid preference.');
    }
    try {
      return await commitWrite(
        doc(uid).update({...prefs, 'updatedAt': FieldValue.serverTimestamp()}),
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> delete(String uid) async {
    try {
      await doc(uid).delete();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  static const _identity = {'uid', 'email', 'createdAt', 'updatedAt'};

  static String _clip(String s, int max) =>
      s.length <= max ? s : s.substring(0, max);
}
