// Firestore security rules tests. Run with `npm test` (starts the emulator).
import { after, before, beforeEach, describe, test } from 'node:test';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  deleteDoc,
  doc,
  getDoc,
  serverTimestamp,
  setDoc,
  updateDoc,
  writeBatch,
  Timestamp,
  setLogLevel,
} from 'firebase/firestore';

const rules = readFileSync(
  fileURLToPath(new URL('../firestore.rules', import.meta.url)),
  'utf8',
);

setLogLevel('silent');

let env;

const ALICE = 'alice';
const BOB = 'bob';

const verifiedCtx = (uid, email = `${uid}@example.com`) =>
  env.authenticatedContext(uid, { email, email_verified: true });
const unverifiedCtx = (uid) =>
  env.authenticatedContext(uid, { email: `${uid}@example.com`, email_verified: false });

function profile(uid, overrides = {}) {
  return {
    uid,
    displayName: 'Alice',
    email: `${uid}@example.com`,
    currencyPreference: 'PKR',
    reminderLeadDays: 3,
    themePreference: 'dark',
    aiEnabled: false,
    notificationsEnabled: true,
    onboardingCompleted: false,
    defaultView: 'list',
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    ...overrides,
  };
}

function subscription(overrides = {}) {
  return {
    serviceName: 'Netflix',
    serviceId: 'netflix',
    plan: 'Standard',
    amountMinor: 110000,
    currency: 'PKR',
    interval: 'monthly',
    startDate: '2026-01-31',
    firstBillingDate: '2026-01-31',
    trialEndDate: null,
    category: 'streaming',
    status: 'active',
    archived: false,
    notes: null,
    website: null,
    source: 'manual',
    sourceRef: null,
    cancelledOn: null,
    pausedOn: null,
    pendingDeletion: false,
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    ...overrides,
  };
}

function receipt(overrides = {}) {
  return {
    merchant: 'Spotify',
    plan: 'Premium',
    amountMinor: 34900,
    currency: 'PKR',
    date: '2026-09-10',
    kind: 'subscription',
    category: 'music',
    subscriptionId: null,
    source: 'camera',
    localFile: 'receipts/abc.jpg',
    note: null,
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    ...overrides,
  };
}

async function seed(path, data) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), path), data);
  });
}

const fixedTs = Timestamp.fromDate(new Date('2026-01-01T00:00:00Z'));

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-onevault',
    firestore: { rules },
  });
});

after(async () => {
  await env.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
});

describe('profile', () => {
  test('owner can create a valid profile', async () => {
    const db = verifiedCtx(ALICE).firestore();
    await assertSucceeds(setDoc(doc(db, `users/${ALICE}`), profile(ALICE)));
  });

  test('unauthenticated access is denied', async () => {
    const db = env.unauthenticatedContext().firestore();
    await assertFails(getDoc(doc(db, `users/${ALICE}`)));
    await assertFails(setDoc(doc(db, `users/${ALICE}`), profile(ALICE)));
  });

  test('unverified users are denied', async () => {
    const db = unverifiedCtx(ALICE).firestore();
    await assertFails(setDoc(doc(db, `users/${ALICE}`), profile(ALICE)));
    await assertFails(getDoc(doc(db, `users/${ALICE}`)));
  });

  test('cross-user read and write are denied', async () => {
    await seed(`users/${ALICE}`, { ...profile(ALICE), createdAt: fixedTs, updatedAt: fixedTs });
    const bob = verifiedCtx(BOB).firestore();
    await assertFails(getDoc(doc(bob, `users/${ALICE}`)));
    await assertFails(updateDoc(doc(bob, `users/${ALICE}`), { aiEnabled: true, updatedAt: serverTimestamp() }));
    await assertFails(deleteDoc(doc(bob, `users/${ALICE}`)));
    await assertFails(setDoc(doc(bob, `users/${ALICE}`), profile(ALICE)));
  });

  test('unexpected fields are rejected', async () => {
    const db = verifiedCtx(ALICE).firestore();
    await assertFails(setDoc(doc(db, `users/${ALICE}`), profile(ALICE, { isAdmin: true })));
  });

  test('missing required fields are rejected', async () => {
    const db = verifiedCtx(ALICE).firestore();
    const p = profile(ALICE);
    delete p.currencyPreference;
    await assertFails(setDoc(doc(db, `users/${ALICE}`), p));
  });

  test('invalid types and ranges are rejected', async () => {
    const db = verifiedCtx(ALICE).firestore();
    await assertFails(setDoc(doc(db, `users/${ALICE}`), profile(ALICE, { reminderLeadDays: 31 })));
    await assertFails(setDoc(doc(db, `users/${ALICE}`), profile(ALICE, { reminderLeadDays: -1 })));
    await assertFails(setDoc(doc(db, `users/${ALICE}`), profile(ALICE, { reminderLeadDays: '3' })));
    await assertFails(setDoc(doc(db, `users/${ALICE}`), profile(ALICE, { currencyPreference: 'pkr' })));
    await assertFails(setDoc(doc(db, `users/${ALICE}`), profile(ALICE, { themePreference: 'neon' })));
    await assertFails(setDoc(doc(db, `users/${ALICE}`), profile(ALICE, { aiEnabled: 'yes' })));
    await assertFails(setDoc(doc(db, `users/${ALICE}`), profile(ALICE, { displayName: 'x'.repeat(81) })));
  });

  test('uid and email must match the token', async () => {
    const db = verifiedCtx(ALICE).firestore();
    await assertFails(setDoc(doc(db, `users/${ALICE}`), profile(ALICE, { uid: BOB })));
    await assertFails(setDoc(doc(db, `users/${ALICE}`), profile(ALICE, { email: 'other@example.com' })));
  });

  test('client-supplied timestamps are rejected on create', async () => {
    const db = verifiedCtx(ALICE).firestore();
    await assertFails(setDoc(doc(db, `users/${ALICE}`), profile(ALICE, { createdAt: fixedTs })));
  });

  test('owner can update preferences but not identity or createdAt', async () => {
    await seed(`users/${ALICE}`, { ...profile(ALICE), createdAt: fixedTs, updatedAt: fixedTs });
    const db = verifiedCtx(ALICE).firestore();
    const ref = doc(db, `users/${ALICE}`);
    await assertSucceeds(updateDoc(ref, { reminderLeadDays: 7, onboardingCompleted: true, updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(ref, { uid: BOB, updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(ref, { createdAt: serverTimestamp(), updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(ref, { reminderLeadDays: 5 })); // updatedAt not bumped
    await assertFails(updateDoc(ref, { extra: 1, updatedAt: serverTimestamp() }));
  });

  test('owner can delete their profile', async () => {
    await seed(`users/${ALICE}`, { ...profile(ALICE), createdAt: fixedTs, updatedAt: fixedTs });
    const db = verifiedCtx(ALICE).firestore();
    await assertSucceeds(deleteDoc(doc(db, `users/${ALICE}`)));
  });
});

describe('subscriptions', () => {
  const subPath = `users/${ALICE}/subscriptions/s1`;

  test('owner can create a valid subscription with its created event in one batch', async () => {
    const db = verifiedCtx(ALICE).firestore();
    const batch = writeBatch(db);
    batch.set(doc(db, subPath), subscription());
    batch.set(doc(db, `${subPath}/events/e1`), {
      type: 'created',
      at: serverTimestamp(),
      amountMinor: 110000,
      currency: 'PKR',
      toStatus: 'active',
    });
    await assertSucceeds(batch.commit());
  });

  test('other users cannot read or write', async () => {
    await seed(subPath, { ...subscription(), createdAt: fixedTs, updatedAt: fixedTs });
    const bob = verifiedCtx(BOB).firestore();
    await assertFails(getDoc(doc(bob, subPath)));
    await assertFails(setDoc(doc(bob, `users/${ALICE}/subscriptions/s2`), subscription()));
    await assertFails(deleteDoc(doc(bob, subPath)));
  });

  test('invalid schema is rejected', async () => {
    const db = verifiedCtx(ALICE).firestore();
    const ref = doc(db, subPath);
    await assertFails(setDoc(ref, subscription({ amountMinor: 11.5 })));
    await assertFails(setDoc(ref, subscription({ amountMinor: -1 })));
    await assertFails(setDoc(ref, subscription({ currency: 'Rupees' })));
    await assertFails(setDoc(ref, subscription({ interval: 'daily' })));
    await assertFails(setDoc(ref, subscription({ category: 'luxury' })));
    await assertFails(setDoc(ref, subscription({ status: 'deleted' })));
    await assertFails(setDoc(ref, subscription({ startDate: '31/01/2026' })));
    await assertFails(setDoc(ref, subscription({ serviceName: '' })));
    await assertFails(setDoc(ref, subscription({ notes: 'x'.repeat(501) })));
    await assertFails(setDoc(ref, subscription({ password: 'hunter2' })));
    await assertFails(setDoc(ref, subscription({ source: 'scraper' })));
    await assertFails(setDoc(ref, subscription({ pendingDeletion: true })));
  });

  test('a trial requires a trial end date', async () => {
    const db = verifiedCtx(ALICE).firestore();
    await assertFails(setDoc(doc(db, subPath), subscription({ status: 'trial', trialEndDate: null })));
    await assertSucceeds(setDoc(doc(db, subPath), subscription({ status: 'trial', trialEndDate: '2026-02-14' })));
  });

  test('updates must preserve createdAt and source and bump updatedAt', async () => {
    await seed(subPath, { ...subscription(), createdAt: fixedTs, updatedAt: fixedTs });
    const ref = doc(verifiedCtx(ALICE).firestore(), subPath);
    await assertSucceeds(updateDoc(ref, { amountMinor: 120000, updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(ref, { source: 'gmail', updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(ref, { createdAt: serverTimestamp(), updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(ref, { amountMinor: 1 }));
  });

  test('a subscription marked for deletion is frozen', async () => {
    await seed(subPath, { ...subscription(), pendingDeletion: true, createdAt: fixedTs, updatedAt: fixedTs });
    const ref = doc(verifiedCtx(ALICE).firestore(), subPath);
    await assertFails(updateDoc(ref, { pendingDeletion: false, updatedAt: serverTimestamp() }));
    await assertSucceeds(deleteDoc(ref));
  });
});

describe('history events', () => {
  const subPath = `users/${ALICE}/subscriptions/s1`;
  const eventPath = `${subPath}/events/e1`;
  const event = { type: 'priceChanged', at: fixedTs, amountMinor: 120000, previousAmountMinor: 110000, currency: 'PKR' };

  beforeEach(async () => {
    await seed(subPath, { ...subscription(), createdAt: fixedTs, updatedAt: fixedTs });
  });

  test('events are append-only', async () => {
    await seed(eventPath, event);
    const db = verifiedCtx(ALICE).firestore();
    await assertSucceeds(getDoc(doc(db, eventPath)));
    await assertFails(updateDoc(doc(db, eventPath), { amountMinor: 1 }));
    await assertFails(deleteDoc(doc(db, eventPath)));
  });

  test('event timestamps must be server time', async () => {
    const db = verifiedCtx(ALICE).firestore();
    await assertFails(setDoc(doc(db, `${subPath}/events/e2`), { type: 'created', at: fixedTs }));
    await assertSucceeds(setDoc(doc(db, `${subPath}/events/e2`), { type: 'created', at: serverTimestamp() }));
  });

  test('invalid events are rejected', async () => {
    const db = verifiedCtx(ALICE).firestore();
    await assertFails(setDoc(doc(db, `${subPath}/events/e3`), { type: 'hacked', at: serverTimestamp() }));
    await assertFails(setDoc(doc(db, `${subPath}/events/e3`), { type: 'created', at: serverTimestamp(), raw: 'x' }));
  });

  test('events cannot be added to a missing subscription', async () => {
    const db = verifiedCtx(ALICE).firestore();
    await assertFails(setDoc(doc(db, `users/${ALICE}/subscriptions/missing/events/e1`), { type: 'created', at: serverTimestamp() }));
  });

  test('events can be deleted only during subscription deletion', async () => {
    await seed(eventPath, event);
    const db = verifiedCtx(ALICE).firestore();
    await assertFails(deleteDoc(doc(db, eventPath)));
    await assertSucceeds(updateDoc(doc(db, subPath), { pendingDeletion: true, updatedAt: serverTimestamp() }));
    await assertFails(setDoc(doc(db, `${subPath}/events/e9`), { type: 'updated', at: serverTimestamp() }));
    await assertSucceeds(deleteDoc(doc(db, eventPath)));
    await assertSucceeds(deleteDoc(doc(db, subPath)));
  });

  test('orphaned events can be cleaned up after the subscription is gone', async () => {
    await seed(eventPath, event);
    await env.withSecurityRulesDisabled(async (ctx) => deleteDoc(doc(ctx.firestore(), subPath)));
    const db = verifiedCtx(ALICE).firestore();
    await assertSucceeds(deleteDoc(doc(db, eventPath)));
  });

  test('other users cannot read or delete events', async () => {
    await seed(eventPath, event);
    const bob = verifiedCtx(BOB).firestore();
    await assertFails(getDoc(doc(bob, eventPath)));
    await assertFails(deleteDoc(doc(bob, eventPath)));
  });
});

describe('receipts', () => {
  const path = `users/${ALICE}/receipts/r1`;

  test('owner can create, update and delete receipt metadata', async () => {
    const db = verifiedCtx(ALICE).firestore();
    await assertSucceeds(setDoc(doc(db, path), receipt()));
    await assertSucceeds(updateDoc(doc(db, path), { note: 'ok', updatedAt: serverTimestamp() }));
    await assertSucceeds(deleteDoc(doc(db, path)));
  });

  test('invalid receipts are rejected', async () => {
    const db = verifiedCtx(ALICE).firestore();
    await assertFails(setDoc(doc(db, path), receipt({ kind: 'photo' })));
    await assertFails(setDoc(doc(db, path), receipt({ rawText: 'full email body' })));
    await assertFails(setDoc(doc(db, path), receipt({ amountMinor: 1.25 })));
    await assertFails(setDoc(doc(db, path), receipt({ merchant: '' })));
  });

  test('cross-user access is denied', async () => {
    await seed(path, { ...receipt(), createdAt: fixedTs, updatedAt: fixedTs });
    const bob = verifiedCtx(BOB).firestore();
    await assertFails(getDoc(doc(bob, path)));
    await assertFails(setDoc(doc(bob, `users/${ALICE}/receipts/r2`), receipt()));
  });
});

describe('default deny', () => {
  test('unknown top-level collections are denied', async () => {
    const db = verifiedCtx(ALICE).firestore();
    await assertFails(setDoc(doc(db, 'admin/config'), { a: 1 }));
    await assertFails(getDoc(doc(db, 'admin/config')));
  });

  test('unknown subcollections under a user are denied', async () => {
    const db = verifiedCtx(ALICE).firestore();
    await assertFails(setDoc(doc(db, `users/${ALICE}/secrets/s1`), { a: 1 }));
  });
});
