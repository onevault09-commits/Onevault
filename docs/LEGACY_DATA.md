# Data from an earlier OneVault build

Found on project `onevault-d2973` on 2026-11-30 (read-only inspection; nothing
was changed or deleted). The app detects this data, explains it, and never
modifies or deletes it.

## What exists

| Path | Written by | Notes |
|---|---|---|
| `users/B1XX…` | earlier build (2026-11-29 09:59 UTC) | profile with only `v` and `createdAt` |
| `users/B1XX…/subscriptions/KZvvowBnKAASbYZ4rQ5R` | earlier build | one subscription in the old format |
| `users/B1XX…/subscriptions/*/events/*` | earlier build | old-format history, if any |
| `users/B1XX…/metadata/*` | earlier build | contents not inspected |
| `users/B1XX…/vault_items/*` | earlier build | contents not inspected. The name suggests password-vault data, which OneVault deliberately does not store any more. Review it yourself before deciding. |

The deployed security rules are also from that build (see "Rules" below).

## Old vs current format

**Profile** — old: `{v, createdAt}`. Current: `uid, displayName, email,
currencyPreference, reminderLeadDays, themePreference, aiEnabled,
notificationsEnabled, onboardingCompleted, defaultView, createdAt, updatedAt`.
Nothing in the old profile needs carrying over (it holds no preferences).

**Subscription** (old fields from the deployed rules → current fields):

| Old | Current | Mapping |
|---|---|---|
| `name` | `serviceName` | same text (max 80) |
| `amountMinor`, `currency` | same | unchanged |
| `cycleUnit` + `cycleInterval` | `interval` | week/1 → `weekly`; month/1 → `monthly`; month/3 → `quarterly`; month/6 → `halfYearly`; year/1 → `yearly`; anything else (e.g. day/N, month/2) has **no equivalent** |
| `startDate` (timestamp) | `startDate` (`YYYY-MM-DD`) | date part in the phone's time zone |
| `nextRenewal` (timestamp) | `firstBillingDate` | the current format anchors renewals on a billing date; using `nextRenewal` keeps future renewals on the same day |
| `trialEndsAt` | `trialEndDate` | date part |
| `cancelledAt` | `cancelledOn` | date part |
| `category` | `category` | `cloudStorage` → `cloud`; `news`, `utilities` → `other`; others unchanged |
| `status` | `status` | unchanged (`active`, `trial`, `paused`, `cancelled`) |
| `notes` | `notes` | max 500 (old allowed 1000) |
| `paymentMethod`, `reminderDaysBefore` | — | not in the current format (reminder lead time is per account) |
| `source` | `source` | unchanged |
| `v`, `createdAt`, `updatedAt` | `createdAt`, `updatedAt` | new timestamps |

Old history events have a different shape (`type` values such as `charged`,
`renewalDateChanged`); they would not be migrated — an `imported` event
(allowed by the current rules) would be written for each migrated record
instead.

## Why the app cannot simply "upgrade" it

Under the current (strict) rules a client may not turn the old profile into
a new one in place: an update must keep `uid` unchanged, and the old profile
has none, and must contain only known fields, and the old one contains `v`.
Writing a new profile therefore means deleting the old one first, which the
app will not do without your explicit decision.

## Options (your choice; nothing happens until you decide)

**Backing up (do this first, whatever you choose).** On the Spark plan the
managed *Import/Export* is not available (it needs Blaze and a Cloud
Storage bucket). Safe options:
- Firebase Console › Firestore Database › open each document and copy its
  fields into a private note. The data set is small (one profile, one
  subscription, plus whatever `metadata` and `vault_items` hold).
- `vault_items` may contain secrets (it was a vault). Do not paste them into
  plain notes, chats or files: move anything you still need into a real
  password manager, then treat the Firestore copy as disposable.
- With your approval, a read-only JSON copy can also be made from this
  machine into a private file outside the repository (`chmod 600`), which
  you delete once you have what you need. Not done without your go-ahead.

**A. Start fresh (simplest, recommended for one subscription).**
1. Back up as above.
2. Delete `users/B1XX…` **and** its subcollections `subscriptions` (and
   their `events`), `metadata`, `vault_items`. Deleting the parent document
   does not delete subcollections; delete each one.
3. Deploy the current rules (below).
4. Open OneVault, sign in: a fresh profile is created; re-add the
   subscription by hand (one record).

**B. In-app migration with your consent (not built yet).** If you prefer, I
can add a one-time "Upgrade data from the earlier build" action on the
legacy-data screen. It would, only after you confirm: (1) read the old
subscriptions and show the mapped result for review, (2) write them as new
records (new IDs, `source: manual`, `sourceRef: legacy:<old id>`), (3)
replace the old profile document (delete + create) — the only deletion, and
only of the empty `{v, createdAt}` profile. Old subscriptions, `metadata` and
`vault_items` would be left untouched for you to delete later. Records with
an interval that has no equivalent would be listed and skipped. This needs
the current rules deployed first and your go-ahead, because it is new
behaviour that writes to your data.

## Rules

Current live rules ≠ `firestore.rules` in this repository. Until the current
rules are deployed, every profile/preference write from this app is refused
(`cloud_firestore/permission-denied`). See `docs/SETUP.md` §2 step 4.
