# Samsung Galaxy A16 — manual test checklist

None of these checks have been performed on a physical device yet. Install
the release APK (`build/app/outputs/flutter-apk/app-release.apk`) and record
pass/fail for each item.

## Before you start
- [ ] Firebase Console: Email/Password **and** Google sign-in enabled, rules deployed (see `SETUP.md`). Without them the app shows a "Setup required" panel naming the missing step — that is expected, not a crash.

## First launch (uninstall the old build first, or clear app data)
- [ ] Splash: logo and wordmark centred.
- [ ] Welcome is the first screen: logo and wordmark centred, three options (Continue with Google, Create account with email, Sign in with email) visible **without scrolling** at the default font size.
- [ ] Create account → verify email → Appearance (Dark / Light / System preview immediately) → currency and reminders → Home.
- [ ] Home stays (never returns to Appearance), including after changing the theme in Settings (Dark → Light → System) and after closing/reopening the app.
- [ ] Sign out → welcome. Sign in → Home, Appearance not shown again.
- [ ] Largest font size: welcome scrolls smoothly; nothing is clipped.

## Account
- [ ] Register with email; verification email arrives; app unlocks after the link.
- [ ] Resend shows a 60-second countdown.
- [ ] Sign in with Google (requires Google sign-in enabled in Firebase).
- [ ] Wrong password shows "Incorrect email or password."
- [ ] Password reset email arrives.
- [ ] Close and reopen the app: still signed in, correct theme immediately.
- [ ] Sign out (online): returns to welcome in the default theme.
- [ ] Turn on airplane mode, edit a subscription, sign out: "Changes not synced yet" appears; *Stay signed in* keeps you in.

## Subscriptions and reminders
- [ ] Add, edit, pause, resume, mark cancelled, archive, delete; history shows each change.
- [ ] Duplicate warning when adding the same service twice.
- [ ] Allow notifications; add a subscription renewing tomorrow with a 1-day lead: reminder arrives around 09:00.
- [ ] Settings › Notifications › Remind me › Custom › enter 14 › Save, then Save: no error; the row shows "14 days before".
- [ ] Custom value 45 is rejected with "Enter a whole number from 0 to 30".
- [ ] Reboot the phone: the reminder still arrives.
- [ ] Android Settings › Apps › OneVault › Force stop, reopen OneVault: the reminder still arrives (reminders are re-registered on every launch).
- [ ] Turn notifications off for OneVault in Android settings, reopen Notifications: the blocked notice and "Allow notifications" appear.
- [ ] Settings › Battery › "Sleeping apps": check OneVault is not put to sleep (Samsung may delay reminders).

## Receipts
- [ ] Scan a paper receipt with the camera; fields are extracted; uncertain fields highlighted.
- [ ] Gallery photo, including one taken with *High efficiency pictures (HEIC)* on.
- [ ] Upload a PDF receipt (text PDF and a scanned PDF).
- [ ] Unsupported file (e.g. a .txt renamed .pdf) is rejected with a message.
- [ ] Developer options › *Don't keep activities* ON → scan a receipt → after the camera returns, the review screen opens with the photo. Turn the option OFF afterwards.
- [ ] Save receipt only; Create subscription from receipt; discarding deletes the file.

## Gmail (after `docs/GMAIL_SETUP.md` steps)
- [ ] Connect Gmail (test user), accept the unverified-app warning, Scan now.
- [ ] Review queue: import one, dismiss one; nothing imported without the form.
- [ ] Revoke OneVault at myaccount.google.com/permissions → Scan → "Reconnect needed".
- [ ] Disconnect: message says whether Google confirmed revocation.

## Insights, reports, AI, cancellation
- [ ] Insights: periods, currency chips (add a USD subscription), breakdown, trend.
- [ ] Monthly report → Share PDF → open the PDF; figures match Insights.
- [ ] Export data → two CSV files open in a spreadsheet app.
- [ ] AI off by default; turning it on shows the disclosure (requires AI Logic enabled in Firebase).
- [ ] Ask a question; answer labelled AI-generated; invented amounts flagged.
- [ ] Subscription detail › How to cancel › official link opens (Netflix, Spotify, …).
- [ ] Write cancellation email → Open in email app → draft pre-filled; nothing sent by OneVault.

## Look and accessibility
- [ ] Dark and light themes on Home, Receipts, Insights, Settings.
- [ ] Settings › Display › Font size maximum and Screen zoom maximum: no clipped or overlapping text on Welcome, Home, Insights, the Add sheet, the add/edit form, Settings and Delete account. (Bottom-navigation labels intentionally stop growing at 1.3×, like Android's own navigation bar; long-press an item to see its label.)
- [ ] TalkBack: bottom navigation, Add button, charts and status counts are announced.

## Delete account (use a throwaway account)
- [ ] Wrong password: nothing is deleted.
- [ ] Correct password + DELETE: returns to welcome; signing in again fails (account gone).
