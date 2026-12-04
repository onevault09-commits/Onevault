import 'package:google_sign_in/google_sign_in.dart';

final _inits = Expando<Future<void>>('googleSignInInit');

/// Initialises [g] exactly once per instance. Sign-in and the separate
/// Gmail connection share the plugin, and `initialize` must not run twice.
Future<void> ensureGoogleSignInInitialized(GoogleSignIn g) =>
    _inits[g] ??= g.initialize().catchError((Object e) {
      _inits[g] = null;
      throw e;
    });

/// Whether initialisation has been requested (used to skip sign-out calls
/// on a never-initialised plugin).
bool googleSignInStarted(GoogleSignIn g) => _inits[g] != null;
