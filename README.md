# OneVault

> **Subscriptions under control.**

OneVault is a Flutter Android application that helps people discover,
organize and manage recurring subscriptions, bills and free trials in
one place.

It brings subscription information together from manually entered
records, uploaded receipts and (with explicit permission) Gmail
receipts. OneVault calculates recurring spending, tracks upcoming
renewals, sends reminders and provides guidance for managing or
cancelling subscriptions.

## Problem

People often forget recurring subscriptions and free trials. Payment
information is scattered across emails and receipts, making it difficult
to understand total spending, spot price increases or remember renewal
dates.

## Target users

-   University students
-   Working professionals and freelancers
-   Families managing multiple subscriptions
-   Anyone paying for streaming, software, gaming, cloud storage,
    education or other recurring services

## Core features

1.  **Subscription ledger** --- add, view, edit, archive and delete
    subscriptions.
2.  **Spending overview** --- monthly and yearly totals, with original
    currencies preserved.
3.  **Renewal automation** --- calculate next billing dates and schedule
    local reminders.
4.  **Free-trial tracking** --- record trial periods and warn before
    paid conversion.
5.  **Receipt capture** --- scan with the camera or import images and
    PDFs.
6.  **Receipt extraction** --- OCR and optional AI-assisted extraction,
    followed by user review.
7.  **Gmail import** --- optional, separately authorized, read-only
    receipt discovery.
8.  **History and detection** --- record price changes, detect possible
    duplicates and preserve subscription events.
9.  **Insights and reports** --- spending trends, category breakdowns
    and shareable monthly reports.
10. **AI assistant** --- explain spending, provide cancellation guidance
    and draft cancellation emails.

OneVault does not automatically cancel subscriptions or send emails on
the user's behalf. Users review imported information and remain in
control of all actions.

## Visual direction

The supplied mockups are the primary visual reference. OneVault uses a
Nothing OS-inspired visual language:

-   Near-black and white foundations, grey surfaces and restrained red
    accents.
-   Dot-matrix-inspired wordmark and selected financial figures.
-   Inter for general interface text; restrained monospace for amounts,
    dates and technical labels.
-   Thin borders, precise spacing, geometric icons and purposeful
    motion.
-   No generic colourful dashboard, glassmorphism or excessive shadows.

### Mockup references

Place the supplied images in `mockups/` using these exact names:

  File                     Reference screen
  ------------------------ ----------------------------
  `home_screen.jpeg`       Home dashboard
  `Insights_screen.jpeg`   Insights and analytics
  `login_screen.jpeg`      Welcome and authentication
  `receipts_screen.jpeg`   Receipt history
  `settings_screen.jpeg`   Settings

The mockups show an iPhone frame. Recreate the app interface, not the
iPhone hardware or status/navigation chrome. The implementation target
is Android and must adapt to the Samsung Galaxy A16.

## Main navigation

Use five positions:

1.  Home
2.  Receipts
3.  Central Add action
4.  Insights
5.  Settings

The central Add action offers: - Add subscription manually - Scan a
receipt with the camera - Upload an image or PDF - Import detected
receipts from Gmail, when connected

Keep the AI assistant accessible from Home or a contextual action; do
not add a sixth bottom-navigation item.

## Technology and constraints

-   Flutter and Dart; Android first
-   Firebase Authentication and Cloud Firestore
-   Riverpod and GoRouter
-   Gmail API, only after explicit user consent
-   On-device OCR where practical
-   Local notifications and Android-compatible background scheduling
-   Firebase Spark plan as the initial budget constraint
-   No Supabase, paid services, Blaze upgrade or Cloud Functions without
    explicit approval
-   Final Android release APK/AAB must be **under 100 MB**, with actual
    build size measured and reported

Keep receipt files on-device by default. Do not store raw Gmail
messages. Store only the minimum extracted subscription data the user
confirms.

## Currency

PKR is the default preference. Each subscription retains its original
currency. Never add amounts in different currencies together unless a
valid, explicit exchange rate is available. Until conversion is
implemented, show separate totals by currency.

## Privacy and permissions

-   Google sign-in and Gmail access are separate.
-   Do not request Gmail permissions during normal sign-in.
-   Gmail access is opt-in and read-only.
-   Explain the Gmail scope before requesting it.
-   Never request permission to send Gmail.
-   Never store raw email bodies or entire messages.
-   Show an import review screen; never silently create subscriptions
    from uncertain detections.
-   AI is opt-in. Disclose what data is sent to the provider and
    minimize the content sent.
-   Never store payment card numbers or subscription-service passwords.

## Project documents

-   `mockups/` --- visual reference images.

## Current status

All four phases are implemented and tested with automated tests (unit,
widget, Firestore-rules emulator tests, and integration tests on an Android
emulator against the Firebase emulators). **Physical-device testing on the
Galaxy A16 has not been done yet** — see
[`docs/DEVICE_TESTING.md`](docs/DEVICE_TESTING.md).

- Setup, Firebase, AI Logic, release signing: [`docs/SETUP.md`](docs/SETUP.md)
- Gmail OAuth and verification: [`docs/GMAIL_SETUP.md`](docs/GMAIL_SETUP.md)
- Firestore rules are prepared and tested but **not deployed**; deploy only
  after review.

## Important product boundary

OneVault is a **subscription tracker and management assistant**, not a
password manager, secure notes application or digital credential vault.
