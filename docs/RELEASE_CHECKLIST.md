# OneVault — release checklist

Work top to bottom. Nothing here has been done for you: each step needs your
account or your approval. Detailed explanations are in
[`SETUP.md`](SETUP.md) and [`GMAIL_SETUP.md`](GMAIL_SETUP.md).

## A. Firebase console (project `onevault-d2973`, Spark plan)
1. *Authentication › Sign-in method*: enable **Email/Password** and **Google**.
2. *Authentication › Templates*: check the verification and password-reset
   email sender name and text.
3. *Firestore Database*: confirm the `(default)` database exists (create it
   in production mode if not; choose the region carefully, it is permanent).
4. *Project settings › Your apps › Android*: confirm package
   `com.onevault.onevault`; the debug SHA-1 `82:8A:7C:…:E6` and its SHA-256
   are already registered.

## B. Security rules (review, then deploy only with your approval)
5. Read `firestore.rules` (owner-only, verified email, field whitelists,
   append-only history, default deny).
6. Re-run the rules tests: `(cd test_rules && npm test)` → expect 29/29.
7. Compile check: `firebase deploy --only firestore:rules --project onevault-d2973 --dry-run`
8. Deploy: `firebase deploy --only firestore:rules --project onevault-d2973`
9. Verify in the console (*Firestore › Rules*) that the published text
   matches the file; earlier versions remain in the rules history.

## C. API key hygiene
10. Google Cloud console › *APIs & Services › Credentials*: restrict the
    Firebase Android key to package `com.onevault.onevault` + your SHA-1s.

## D. Release signing
11. Create the upload keystore outside the project (`SETUP.md` §7), back it up
    offline, store passwords in a password manager.
12. Create `android/key.properties` (git-ignored, `chmod 600`).
13. Get fingerprints: `keytool -list -v -keystore ~/.android-keys/onevault-upload.jks -alias onevault`
14. Add the release SHA-1 and SHA-256 in Firebase (*Project settings › Your
    apps › Android › Add fingerprint*), add the SHA-1 to the API key
    restriction (step 10), then `flutterfire configure --project=onevault-d2973 --platforms=android`.
15. Rebuild:
    ```bash
    flutter build apk --release
    flutter build appbundle --release
    ~/Android/Sdk/build-tools/36.0.0/apksigner verify --print-certs build/app/outputs/flutter-apk/app-release.apk
    ```
    The signer must no longer be `CN=Android Debug`. Sizes must stay < 100 MB.

## E. Optional features
16. **AI assistant**: read Google's current Gemini API terms for unpaid use;
    if prompts may be used to improve Google products, update the in-app
    disclosure first (code change, needs approval). Then *AI Logic › Get
    started › Gemini Developer API*. **Do not enforce App Check** (the app
    has no App Check SDK yet).
17. **Gmail import** (test users only): enable the Gmail API, configure the
    consent screen (External, Testing), add the `gmail.readonly` scope, add
    test users (`GMAIL_SETUP.md` §1–4). Public release requires Google's
    restricted-scope verification and a security assessment that may be paid.

## F. Device testing
18. Install the release APK on the Galaxy A16 and work through
    [`DEVICE_TESTING.md`](DEVICE_TESTING.md). Record results.

## G. Before publishing
19. Re-run: `dart format --set-exit-if-changed .`, `flutter analyze`,
    `flutter test`, the rules tests, and the emulator integration suites.
20. Confirm no secrets are tracked: `google-services.json`,
    `firebase_options.dart`, `key.properties` and `*.jks` must be git-ignored.
21. Google Play (if used): Play App Signing, privacy policy URL, Data safety
    form (account data in Firestore; optional Gmail read-only; optional AI
    processing by Google), content rating.
