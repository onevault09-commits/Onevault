/// Compile-time configuration supplied with `--dart-define`.
abstract final class AppConfig {
  /// Route Firebase Auth/Firestore to the local emulator suite
  /// (`--dart-define=USE_FIREBASE_EMULATORS=true`). Debug/testing only.
  static const useFirebaseEmulators = bool.fromEnvironment(
    'USE_FIREBASE_EMULATORS',
  );

  /// Emulator host. 10.0.2.2 is the host loopback from an Android emulator.
  static const emulatorHost = String.fromEnvironment(
    'FIREBASE_EMULATOR_HOST',
    defaultValue: '10.0.2.2',
  );

  static const authEmulatorPort = 9099;
  static const firestoreEmulatorPort = 8080;

  static const appVersion = '1.0.0';

  /// Gemini model used through Firebase AI Logic (Gemini Developer API).
  /// Override with `--dart-define=AI_MODEL=<model>` if Google retires it.
  static const aiModel = String.fromEnvironment(
    'AI_MODEL',
    defaultValue: 'gemini-2.5-flash',
  );
}
