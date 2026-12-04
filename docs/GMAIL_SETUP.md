# Gmail import — Google Cloud setup

OneVault's Gmail import is optional and separate from signing in. It asks
for exactly one scope, only after the user taps **Settings › Gmail
connection › Connect Gmail** and confirms an explanation:

```
https://www.googleapis.com/auth/gmail.readonly
```

OneVault never requests send, modify, compose, labels or delete scopes,
never stores raw messages, and imports nothing without the user confirming
each item in the review form.

These steps are done once by the project owner in the Google Cloud console
for the Firebase project (`onevault-d2973`). They require your account and
cannot be automated by the app.

## Current status

| Item | Status |
|---|---|
| Android OAuth client for `com.onevault.onevault` with this machine's debug SHA-1 | Present in `google-services.json` (checked) |
| Web client ID used by Credential Manager | Present in `google-services.json` (checked) |
| Gmail API enabled | **Not verified — you must check (step 1)** |
| Consent screen, `gmail.readonly` scope, test users | **Not verified — you must configure (step 2)** |
| Release-key SHA fingerprints | **Not added — needed once you create a release key (step 3)** |
| Restricted-scope verification / security assessment | **Not started (step 5)** |

**Gmail import is not production-ready.** Until steps 1–2 are done it will
not work at all; until step 5 is complete it must stay limited to test
users.

## 1. Enable the Gmail API

1. Open <https://console.cloud.google.com/apis/library/gmail.googleapis.com>
   with the `onevault-d2973` project selected.
2. Click **Enable**.

Without this, a scan shows: *"The Gmail API is not enabled for this app's
Google Cloud project (setup required)."*

## 2. OAuth consent screen (Google Auth Platform)

1. Open **Google Auth Platform › Branding** and set the app name
   (OneVault), user support email and developer contact email.
2. **Audience**: choose **External**. Leave the publishing status as
   **Testing** for now.
3. **Data access**: add the scope
   `https://www.googleapis.com/auth/gmail.readonly`. Google lists it as a
   *restricted* scope.
4. **Audience › Test users**: add every Google account that will connect
   Gmail during testing (for example the account on your Galaxy A16).

## 3. Android OAuth client and SHA fingerprints

Google sign-in and Gmail authorization use the Android OAuth client that
Firebase created for package `com.onevault.onevault`.

- The **debug** SHA-1 of this machine
  (`82:8A:7C:12:0C:E6:CC:07:D0:07:46:32:7C:62:7F:F6:3E:A9:F2:E6`) is already
  registered in Firebase, so debug builds work.
- For **release** builds signed with your own upload key, add that key's
  SHA-1 and SHA-256 in **Firebase console › Project settings › Your apps ›
  Android app › Add fingerprint**, then download the new
  `google-services.json` into `android/app/`.
  Get the fingerprints with:
  `keytool -list -v -keystore <your-upload-key.jks> -alias <alias>`
- If you publish through Google Play with Play App Signing, also add the
  **App signing key** SHA-1/SHA-256 shown in Play Console.

The web client (`client_type 3`) in `google-services.json` is used as the
server client ID for Credential Manager; no client secret is ever needed in
the app.

## 4. Testing-mode limitations

While the consent screen is in **Testing**:

- Only the listed **test users** (up to 100) can connect Gmail. Other
  accounts see an "access blocked / app not verified" error, which OneVault
  reports as *"Gmail access was not granted."*
- Users see an "unverified app" warning and must choose to continue.
- Authorizations for apps in Testing expire after about **7 days**. OneVault
  detects this and shows **Reconnect needed**; the user taps **Reconnect
  Gmail**.

## 5. Production (restricted-scope verification)

`gmail.readonly` is a restricted scope. Before publishing to all users,
Google requires:

1. Moving the consent screen to **In production** and submitting it for
   **OAuth verification** (privacy policy URL on a verified domain, app
   homepage, scope justification and a demo video of the consent flow).
2. Passing an annual **third-party security assessment** (CASA) required
   for restricted Gmail scopes. The assessor may charge a fee — treat this as a paid
   step and needs your approval before starting.

Until verification is complete, keep Gmail import limited to test users. Do
not try to bypass these requirements; the app does not claim production
readiness for Gmail.

## 6. How access is handled in the app

| Situation | What happens / what the user sees |
|---|---|
| Not connected | Gmail is never contacted. |
| Consent cancelled or denied | "Connection cancelled / not granted". Nothing accessed. |
| Token expired | Silent refresh once; otherwise **Reconnect needed**. |
| Access revoked at myaccount.google.com | API returns 401 → **Reconnect needed**. |
| Different account on the phone | **Reconnect needed** (mailbox mismatch). |
| Your subscriptions cannot be loaded | The scan does not run ("OneVault cannot check for duplicates. Nothing was scanned."), so already-tracked services are never offered as new. |
| Scope not granted | "Read-only Gmail permission was not granted. Reconnect and allow it." |
| **Disconnect** | OneVault obtains a token (silently if the app was restarted) and calls `https://oauth2.googleapis.com/revoke`. It says access was revoked **only if Google answers HTTP 200**. If Google rejects the token, the request fails, or no token can be obtained (for example the Google account was removed from the phone), it says revocation was **not confirmed** and points to <https://myaccount.google.com/permissions>. Local connection data and the review queue are cleared in every case. |
| **OneVault sign-out** | Revocation runs *before* Google and Firebase sign-out, while silent authorization still works, with the same honest reporting. Then all Gmail and account-specific device settings are cleared, so the next user on the phone starts disconnected. Subscriptions, receipts and receipt files are **not** deleted. |

Imported subscriptions keep only extracted fields plus a one-way hash of
the message id (`sourceRef`) to prevent duplicate imports. Raw messages,
subjects and bodies are never stored.

## 7. Manual checklist for you

1. Enable the Gmail API for `onevault-d2973` (step 1).
2. Configure the consent screen, add the `gmail.readonly` scope and add the
   Galaxy A16's Google account as a test user (step 2).
3. On the phone: Settings › Gmail connection › Connect Gmail, accept the
   "unverified app" warning (expected in testing mode), then Scan now.
4. Before any public release: add release SHA fingerprints (step 3) and
   complete restricted-scope verification (step 5, may involve a paid
   assessment that needs your approval).
