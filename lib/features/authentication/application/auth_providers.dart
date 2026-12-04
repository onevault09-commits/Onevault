import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../shared/providers.dart';
import '../../settings/data/profile_repository.dart';
import '../../settings/domain/user_profile.dart';
import '../data/auth_repository.dart';

final googleSignInProvider = Provider<GoogleSignIn>(
  (ref) => GoogleSignIn.instance,
);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(
    ref.watch(firebaseAuthProvider),
    ref.watch(googleSignInProvider),
  ),
);

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepository(ref.watch(firestoreProvider)),
);

/// The raw Firebase user stream.
final authUserProvider = StreamProvider<User?>(
  (ref) => ref.watch(authRepositoryProvider).userChanges(),
);

/// Identity of the signed-in session, deduplicated so dependants only
/// rebuild when the uid or verification state actually changes.
typedef SessionKey = ({String uid, bool verified});

final sessionKeyProvider = Provider<AsyncValue<SessionKey?>>((ref) {
  final user = ref.watch(authUserProvider);
  return user.whenData(
    (u) =>
        u == null ? null : (uid: u.uid, verified: AuthRepository.isVerified(u)),
  );
});

/// Ensures the profile document exists once per verified session.
final profileBootstrapProvider = FutureProvider<bool>((ref) async {
  final key = ref.watch(sessionKeyProvider).value;
  if (key == null || !key.verified) return false;
  final user = ref.read(authRepositoryProvider).currentUser;
  if (user == null) return false;
  return ref.read(profileRepositoryProvider).ensureProfile(user);
});

/// The signed-in user's profile (null when signed out or not yet created).
final profileProvider = StreamProvider<UserProfile?>((ref) {
  final key = ref.watch(sessionKeyProvider).value;
  if (key == null || !key.verified) return Stream.value(null);
  return ref.watch(profileRepositoryProvider).watch(key.uid);
}, retry: noAutomaticRetry);

/// Current uid for verified sessions, or null.
final currentUidProvider = Provider<String?>((ref) {
  final key = ref.watch(sessionKeyProvider).value;
  return key != null && key.verified ? key.uid : null;
});

enum SessionStatus {
  loading,
  signedOut,
  unverified,
  preparingProfile,
  profileError,
  onboarding,
  ready,
}

/// High-level session state that drives routing.
final sessionStatusProvider = Provider<SessionStatus>((ref) {
  final key = ref.watch(sessionKeyProvider);
  if (key.isLoading && !key.hasValue) return SessionStatus.loading;
  final k = key.value;
  if (k == null) return SessionStatus.signedOut;
  if (!k.verified) return SessionStatus.unverified;
  final profile = ref.watch(profileProvider);
  final boot = ref.watch(profileBootstrapProvider);
  // A failed profile check (e.g. data from an incompatible older build)
  // wins over a parsed profile, so such a profile never enters onboarding.
  if (boot.hasError) return SessionStatus.profileError;
  final p = profile.value;
  if (p == null) {
    if (boot.hasError || profile.hasError) return SessionStatus.profileError;
    return SessionStatus.preparingProfile;
  }
  return p.onboardingCompleted ? SessionStatus.ready : SessionStatus.onboarding;
});
