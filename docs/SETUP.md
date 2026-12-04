# OneVault — setup

Everything in this file is done once by the project owner. Nothing here
requires the Firebase Blaze plan or any paid service.

## 1. Tooling

- Flutter 3.50 (Dart 3.14), Android SDK with platform 37, Java 17 for Gradle.
- Firebase CLI (`npm i -g firebase-tools`) and **Java 21+** for the local
  emulators (Android Studio's bundled JBR works:
  `JAVA_HOME=/opt/android-studio/jbr`).
- Node 20+ for the security-rules tests.

## 2. Firebase project

The app uses project `onevault-d2973` (Spark plan).

1. **Generate the client config** (git-ignored; templates are committed):
   ```bash
   flutterfire configure --project=onevault-d2973 --platforms=android
   ```
   This writes `lib/firebase_options.dart` and
   `android/app/google-services.json`.
2. **Authentication › Sign-in method:** enable *Email/Password* and *Google*.
3. **Firestore:** create the `(default)` database if it does not exist
   (*Build › Firestore Database › Create database*, production mode, pick a
   region close to your users — the region cannot be changed later).
4. **Security rules:** review `firestore.rules`, run the tests (§6), then
   deploy only when you approve it:
   ```bash
   firebase deploy --only firestore:rules --project onevault-d2973 --dry-run   # compile check only
   firebase deploy --only firestore:rules --project onevault-d2973             # publishes the rules
   ```
   Until you deploy, the live project keeps whatever rules it has now.
   Previous versions stay available under *Firestore › Rules › history* for
   rollback.
5. **Restrict the API key** (the Firebase key in `google-services.json` is an
   identifier, not a secret, but it should be limited): Google Cloud console ›
   *APIs & Services › Credentials* › the key named *Android key (auto created
   by Firebase)* › *Application restrictions: Android apps* › add package
   `com.onevault.onevault` with each SHA-1 you use (debug and release).
   Leave *API restrictions* as Firebase configured them.

Spark (free) plan limits that apply: Firestore 50,000 document reads,
20,000 writes and 20,000 deletes per day and 1 GiB stored. A single user's
ledger is far below this.

### Troubleshooting: "Setup required" screens

The app explains configuration problems instead of failing silently. Each
panel names the missing step and shows a technical code (e.g.
`firebase_auth/operation-not-allowed`).

| Panel | Where | Cause | Fix |
|---|---|---|---|
| Email sign-in is turned off | Login / Register | Email/Password provider disabled (**confirmed on the live project on 2026-11-30**: it returns `PASSWORD_LOGIN_DISABLED`) | §2 step 2 |
| Google sign-in is not set up | Welcome | Google provider disabled, or this APK's SHA-1 not registered | §2 step 2, §3 |
| Cloud Firestore refused access | After sign-in | Rules not deployed (the default production rules deny everything) | §2 step 4 |
| Firestore database not created | After sign-in | No `(default)` database | §2 step 3 |
| This account has data from an older OneVault build | After sign-in | `users/{uid}` was written by an earlier, incompatible build (**found on the live project on 2026-11-30**, together with rules from that build) | See [`LEGACY_DATA.md`](LEGACY_DATA.md): back up, then delete that user's documents and subcollections (your decision — the app never deletes them); deploy the current rules |
| Firebase is not configured | At launch | Missing/invalid `google-services.json` / `firebase_options.dart` | §2 step 1 |

Subscription records the app cannot read (older format) are skipped and
counted on Home ("could not be read by this version"); they are never
changed or deleted.

**Live project state found on 2026-11-30 (read-only check):** the deployed
Firestore rules are *not* this repository's `firestore.rules` — they belong
to an earlier build (profile `{v, createdAt}`, `allow update: if false`).
With those rules every preference change and "Get started" is rejected.
Deploy the current rules (§2 step 4) after review. One user document
(`users/B1XX…`) holds data from that earlier build, including
`subscriptions`, `metadata` and `vault_items` subcollections.

A connection problem is shown separately ("Check your connection") and is
never reported as a setup problem.

## 3. Google sign-in

The debug SHA-1 of this development machine is registered. For any other
machine or a release key, add its SHA-1 and SHA-256 under *Project settings ›
Your apps › Android* and re-run `flutterfire configure`.
`keytool -list -v -keystore <keystore> -alias <alias>` prints them.

## 4. Gmail import (optional)

See [`GMAIL_SETUP.md`](GMAIL_SETUP.md): enable the Gmail API, configure the
OAuth consent screen with the `gmail.readonly` scope, and add test users.
Gmail import is **not production-ready** until Google's restricted-scope
verification is complete.

## 5. AI assistant (optional, off by default)

The assistant uses **Firebase AI Logic with the Gemini Developer API**. No
API key is embedded in the app; requests go through the Firebase project.

1. Firebase console › **AI Logic** › *Get started* › choose **Gemini
   Developer API** (available on the Spark plan with free-tier limits).
2. **App Check — do not enforce yet.** This build does not include the App
   Check SDK, so it sends no App Check tokens. If you turn on *enforcement*
   for AI Logic or Firestore now, those requests from the app will be
   rejected. Integrating App Check (package `firebase_app_check`, Play
   Integrity provider, SHA-256 registered, then *monitor* before *enforce*)
   is a code change for a later release. Until then, anyone who extracts the
   app's Firebase config could spend the project's free AI quota.
3. The model defaults to `gemini-2.5-flash`. If Google retires it, build with
   `--dart-define=AI_MODEL=<model>`.

Free-tier limits: the Gemini Developer API free tier has per-minute and
per-day request limits that vary by model and are published by Google;
when exceeded the app shows "The free AI limit has been reached". Some
regions are not supported ("not available in your region"). **Check
Google's current Gemini API terms before enabling:** for unpaid use, Google
may use prompts and responses to improve its products. OneVault's in-app
disclosure says what is sent and to whom but does not currently mention
this; update it if the terms apply.

Without step 1 the app shows "The AI assistant is not set up for this app
yet". Users must still turn AI on in Settings › AI assistant.

## 6. Running tests

```bash
dart format .
flutter analyze
flutter test                                  # unit + widget tests
(cd test_rules && npm install && npm test)   # Firestore rules (emulator)
```

Integration tests run on an Android emulator against the local Auth and
Firestore emulators (never the live project):

```bash
JAVA_HOME=/opt/android-studio/jbr firebase emulators:start --only auth,firestore --project onevault-d2973
flutter test integration_test/<name>_test.dart -d emulator-5554 \
  --dart-define=USE_FIREBASE_EMULATORS=true
```

Suites: `auth_flow`, `ledger_flow`, `session_cache`, `account_deletion`,
`ocr_pdf` (no Firebase needed), and `screens_tour` (visual review helper).

## 7. Release build

1. Create an upload keystore **outside the project folder** (keytool prompts
   for the passwords; do not pass them on the command line, where they would
   land in shell history):
   ```bash
   mkdir -p ~/.android-keys && chmod 700 ~/.android-keys
   keytool -genkeypair -v -keystore ~/.android-keys/onevault-upload.jks \
     -storetype PKCS12 -keyalg RSA -keysize 4096 -validity 10000 -alias onevault
   chmod 600 ~/.android-keys/onevault-upload.jks
   ```
   Store the passwords in a password manager and keep an **offline backup**
   of the `.jks` file (e.g. an encrypted USB drive). If you publish on Google
   Play, enrol in **Play App Signing**: Google holds the app-signing key and
   this file is only the *upload* key, which Google can reset if it is lost.
   Without Play App Signing, losing this key means you can never update the
   app.
2. Create `android/key.properties` (git-ignored; `chmod 600` it):
   ```properties
   storeFile=/home/<you>/.android-keys/onevault-upload.jks
   storePassword=...
   keyAlias=onevault
   keyPassword=...
   ```
   Without it, release builds are signed with the debug key (testing only).
3. Add the keystore's SHA fingerprints to Firebase (§3) and to the API key
   restriction (§2 step 5).
4. Build:
   ```bash
   flutter build apk --release        # sideloadable APK (ARM only)
   flutter build appbundle --release  # Google Play upload
   ```
   Without `key.properties` the "release" artifacts are signed with the
   **debug key** — fine for installing on your own phone, rejected by Google
   Play. Check with
   `~/Android/Sdk/build-tools/36.0.0/apksigner verify --print-certs <apk>`
   (the signer must not say `CN=Android Debug`).
   Release builds include only `armeabi-v7a` and `arm64-v8a` (every Android
   phone, including the Galaxy A16); x86_64 is excluded to stay well under
   the 100 MB budget.

## 8. Environment note (this machine)

The Flutter SDK is the AUR package, mounted through a `unionfs` overlay at
`~/.cache/flutter_sdk`. If `flutter` reports *Transport endpoint is not
connected*, the overlay process died; run
`fusermount3 -u ~/.cache/flutter_sdk` and `flutter` remounts it.
