// Tests for giving stamps (Phase 2, step 3): the batch of ledger entry +
// profile stampCount + day counter, as LoyaltyRepository.issueStamps
// writes it, and every way of cheating it.
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  getCountFromServer,
  getDocs,
  query,
  where,
  increment,
  serverTimestamp,
  setDoc,
  Timestamp,
  updateDoc,
  writeBatch,
} from 'firebase/firestore';

let env;

/** The UK calendar day of [date] as 'YYYY-MM-DD' (same as ukDay in Dart). */
const ukDay = (date = new Date()) =>
  new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Europe/London',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(date);

const daysAgo = (n) => ukDay(new Date(Date.now() - n * 24 * 3600 * 1000));

const db = (uid) => env.authenticatedContext(uid, { email: `${uid}@example.com` }).firestore();

const seed = (path, data) =>
  env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), path), data));

const profile = (role, stampCount = 0) => ({
  email: 'x@example.com',
  role,
  stampCount,
  marketingOptIn: false,
  customerCode: 'K7QM3XRA',
});

let scanCounter = 0;

/**
 * Writes one stamp batch as the app does. [tweak] lets a test change one
 * part (quantity on the ledger vs the increments, the day, etc.).
 */
function stampBatch(firestore, {
  uid = 'alice',
  quantity = 1,
  id = `scan-${++scanCounter}`,
  day = ukDay(),
  ledgerQuantity = quantity,
  profileIncrement = quantity,
  dayIncrement = quantity,
  staffUid = 'till',
  skipLedger = false,
  skipProfile = false,
  skipDay = false,
  extraProfile = {},
} = {}) {
  const batch = writeBatch(firestore);
  if (!skipLedger) {
    batch.set(doc(firestore, `stampLedger/${id}`), {
      uid,
      type: 'stamp',
      quantity: ledgerQuantity,
      day,
      staffUid,
      scannedAt: Timestamp.now(),
      createdAt: serverTimestamp(),
    });
  }
  if (!skipProfile) {
    batch.update(doc(firestore, `users/${uid}`), {
      stampCount: increment(profileIncrement),
      lastLedgerId: id,
      ...extraProfile,
    });
  }
  if (!skipDay) {
    batch.set(doc(firestore, `users/${uid}/days/${day}`), { stamps: increment(dayIncrement) }, { merge: true });
  }
  return batch.commit();
}

const till = () => db('till');

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-cafe-loyalty',
    firestore: { rules: readFileSync('../firestore.rules', 'utf8') },
  });
});

beforeEach(async () => {
  await env.clearFirestore();
  await seed('users/till', profile('staff'));
  await seed('users/boss', profile('owner'));
  await seed('users/alice', profile('customer', 3));
  await seed('users/bob', profile('customer'));
});

after(() => env.cleanup());

// (withSecurityRulesDisabled doesn't return the callback's value, so
// copy it out.)
const stampsOf = async (uid) => {
  let count;
  await env.withSecurityRulesDisabled(async (ctx) => {
    count = (await getDoc(doc(ctx.firestore(), `users/${uid}`))).data().stampCount;
  });
  return count;
};

describe('giving stamps', () => {
  test('staff can give 1 to 5 stamps', async () => {
    await assertSucceeds(stampBatch(till(), { quantity: 1, staffUid: 'till' }));
    await assertSucceeds(stampBatch(till(), { uid: 'bob', quantity: 5, staffUid: 'till' }));
    assert(await stampsOf('alice') === 4);
    assert(await stampsOf('bob') === 5);
  });

  test('the owner can give stamps too', async () => {
    await assertSucceeds(stampBatch(db('boss'), { quantity: 2, staffUid: 'boss' }));
  });

  test('customers cannot give stamps (to themselves or anyone)', async () => {
    await assertFails(stampBatch(db('alice'), { uid: 'alice', staffUid: 'alice' }));
    await assertFails(stampBatch(db('alice'), { uid: 'bob', staffUid: 'alice' }));
  });

  test('signed-out users cannot give stamps', async () => {
    await assertFails(stampBatch(env.unauthenticatedContext().firestore(), { staffUid: 'till' }));
  });

  test('0, 6, or fractional quantities are refused', async () => {
    for (const quantity of [0, 6, 1.5, -1]) {
      await assertFails(stampBatch(till(), { quantity, staffUid: 'till' }));
    }
  });

  test('cannot stamp a staff or owner account, or yourself', async () => {
    await assertFails(stampBatch(till(), { uid: 'boss', staffUid: 'till' }));
    await assertFails(stampBatch(db('boss'), { uid: 'boss', staffUid: 'boss' }));
    await assertFails(stampBatch(till(), { uid: 'till', staffUid: 'till' }));
  });

  test('must record who gave the stamps truthfully', async () => {
    await assertFails(stampBatch(till(), { staffUid: 'boss' }));
  });
});

describe('the three writes must match', () => {
  test('profile goes up by more than the ledger says', async () => {
    await assertFails(stampBatch(till(), { quantity: 1, profileIncrement: 3, staffUid: 'till' }));
  });

  test('day counter does not match', async () => {
    await assertFails(stampBatch(till(), { quantity: 2, dayIncrement: 1, staffUid: 'till' }));
  });

  test('ledger entry missing', async () => {
    await assertFails(stampBatch(till(), { skipLedger: true, staffUid: 'till' }));
  });

  test('profile change missing', async () => {
    await assertFails(stampBatch(till(), { skipProfile: true, staffUid: 'till' }));
  });

  test('day counter missing', async () => {
    await assertFails(stampBatch(till(), { skipDay: true, staffUid: 'till' }));
  });

  test('staff cannot change other profile fields while stamping', async () => {
    await assertFails(stampBatch(till(), { staffUid: 'till', extraProfile: { role: 'owner' } }));
  });

  test("one customer's ledger entry can't also stamp someone else", async () => {
    const firestore = till();
    const batch = writeBatch(firestore);
    const id = 'scan-shared';
    const day = ukDay();
    // A perfectly valid stamp for Bob...
    batch.set(doc(firestore, `stampLedger/${id}`), {
      uid: 'bob', type: 'stamp', quantity: 1, day, staffUid: 'till',
      scannedAt: Timestamp.now(), createdAt: serverTimestamp(),
    });
    batch.update(doc(firestore, 'users/bob'), { stampCount: increment(1), lastLedgerId: id });
    batch.set(doc(firestore, `users/bob/days/${day}`), { stamps: increment(1) }, { merge: true });
    // ...sneaking in stamps for Alice that point at the same entry.
    batch.update(doc(firestore, 'users/alice'), { stampCount: increment(1), lastLedgerId: id });
    await assertFails(batch.commit());
  });

  test('profile stamps cannot be changed without a ledger entry', async () => {
    await assertFails(updateDoc(doc(till(), 'users/alice'), { stampCount: 99 }));
  });
});

describe('daily counter and duplicates', () => {
  // The demo café has no daily limit (dailyStampCap() == 0 in the rules).
  test('no daily limit: many scans in one day are all fine', async () => {
    for (let i = 0; i < 3; i++) {
      await assertSucceeds(stampBatch(till(), { quantity: 5, staffUid: 'till' }));
    }
    assert(await stampsOf('alice') === 18);
  });

  test('the day counter still has to add up', async () => {
    await assertSucceeds(stampBatch(till(), { quantity: 5, staffUid: 'till' }));
    await assertFails(stampBatch(till(), { quantity: 2, dayIncrement: 0, staffUid: 'till' }));
  });

  test('the same scan id cannot be used twice', async () => {
    await assertSucceeds(stampBatch(till(), { id: 'scan-once', staffUid: 'till' }));
    await assertFails(stampBatch(till(), { id: 'scan-once', staffUid: 'till' }));
  });

  test('a scan from yesterday (synced late) is fine; a week ago is not', async () => {
    await assertSucceeds(stampBatch(till(), { day: daysAgo(1), staffUid: 'till' }));
    await assertFails(stampBatch(till(), { day: daysAgo(7), staffUid: 'till' }));
  });

  test('a day in the future is refused', async () => {
    await assertFails(stampBatch(till(), { day: daysAgo(-2), staffUid: 'till' }));
  });

  test('nonsense days are refused', async () => {
    await assertFails(stampBatch(till(), { day: 'tomorrow', staffUid: 'till' }));
  });
});

describe('ledger and reading', () => {
  test('ledger entries can never be edited or deleted', async () => {
    await assertSucceeds(stampBatch(till(), { id: 'scan-x', staffUid: 'till' }));
    await assertFails(updateDoc(doc(till(), 'stampLedger/scan-x'), { quantity: 5 }));
    await assertFails(deleteDoc(doc(till(), 'stampLedger/scan-x')));
  });

  test('staff can read customer profiles; customers only their own', async () => {
    await assertSucceeds(getDoc(doc(till(), 'users/alice')));
    await assertFails(getDoc(doc(db('bob'), 'users/alice')));
  });

  test('customers can read their own ledger entries, not others\'', async () => {
    await assertSucceeds(stampBatch(till(), { id: 'scan-a', staffUid: 'till' }));
    await assertSucceeds(getDoc(doc(db('alice'), 'stampLedger/scan-a')));
    await assertFails(getDoc(doc(db('bob'), 'stampLedger/scan-a')));
  });

  test('day counters cannot be written on their own', async () => {
    await assertFails(setDoc(doc(till(), `users/alice/days/${ukDay()}`), { stamps: 0 }));
  });
});

describe('the till keeping an offline copy', () => {
  test('staff can list all customers and all codes', async () => {
    await seed('customerCodes/K7QM3XRA', { uid: 'alice' });
    await assertSucceeds(
      getDocs(query(collection(till(), 'users'), where('role', '==', 'customer'))),
    );
    await assertSucceeds(getDocs(collection(till(), 'customerCodes')));
  });

  test('customers cannot list other customers or codes', async () => {
    await assertFails(
      getDocs(query(collection(db('alice'), 'users'), where('role', '==', 'customer'))),
    );
    await assertFails(getDocs(collection(db('alice'), 'customerCodes')));
  });
});

describe('owner dashboard', () => {
  test("owner can list today's ledger and count customers", async () => {
    await assertSucceeds(stampBatch(till(), { staffUid: 'till' }));
    await assertSucceeds(
      getDocs(query(collection(db('boss'), 'stampLedger'), where('day', '==', ukDay()))),
    );
    await assertSucceeds(
      getCountFromServer(query(collection(db('boss'), 'users'), where('role', '==', 'customer'))),
    );
  });

  test('customers cannot list the whole ledger', async () => {
    await assertFails(
      getDocs(query(collection(db('alice'), 'stampLedger'), where('day', '==', ukDay()))),
    );
  });
});

describe('download my data', () => {
  test('a customer can query their own history and day counters', async () => {
    await assertSucceeds(stampBatch(till(), { staffUid: 'till' }));
    await assertSucceeds(
      getDocs(query(collection(db('alice'), 'stampLedger'), where('uid', '==', 'alice'))),
    );
    await assertSucceeds(getDocs(collection(db('alice'), 'users/alice/days')));
  });

  test("but not someone else's", async () => {
    await assertFails(
      getDocs(query(collection(db('alice'), 'stampLedger'), where('uid', '==', 'bob'))),
    );
    await assertFails(getDocs(collection(db('alice'), 'users/bob/days')));
  });
});

function assert(condition) {
  if (!condition) throw new Error('assertion failed');
}
