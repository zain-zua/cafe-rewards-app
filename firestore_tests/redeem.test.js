// Tests for redeeming a free drink (Phase 2, step 5): a 'redeem' ledger
// entry plus the profile's stampCount going down by exactly 8, in one
// batch, as LoyaltyRepository.redeemReward writes it.
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  deleteDoc,
  doc,
  getDoc,
  increment,
  serverTimestamp,
  setDoc,
  Timestamp,
  updateDoc,
  writeBatch,
} from 'firebase/firestore';

let env;

const ukDay = (date = new Date()) =>
  new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Europe/London',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(date);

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

const stampsOf = async (uid) => {
  let count;
  await env.withSecurityRulesDisabled(async (ctx) => {
    count = (await getDoc(doc(ctx.firestore(), `users/${uid}`))).data().stampCount;
  });
  return count;
};

let counter = 0;

/** A redeem batch as the app writes it; [tweak] bends one part of it. */
function redeemBatch(firestore, {
  uid = 'alice',
  id = `redeem-${++counter}`,
  staffUid = 'till',
  quantity = -8,
  profileChange = -8,
  type = 'redeem',
  extraProfile = {},
  skipLedger = false,
  skipProfile = false,
} = {}) {
  const batch = writeBatch(firestore);
  if (!skipLedger) {
    batch.set(doc(firestore, `stampLedger/${id}`), {
      uid,
      type,
      quantity,
      day: ukDay(),
      staffUid,
      scannedAt: Timestamp.now(),
      createdAt: serverTimestamp(),
    });
  }
  if (!skipProfile) {
    batch.update(doc(firestore, `users/${uid}`), {
      stampCount: increment(profileChange),
      lastLedgerId: id,
      ...extraProfile,
    });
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
  await seed('users/boss', profile('owner', 20));
  await seed('users/alice', profile('customer', 19)); // 2 free drinks, 3 over
  await seed('users/bob', profile('customer', 7)); // not enough yet
});

after(() => env.cleanup());

function assert(condition) {
  if (!condition) throw new Error('assertion failed');
}

describe('redeeming a free drink', () => {
  test('staff can redeem: 8 stamps off, leftovers stay', async () => {
    await assertSucceeds(redeemBatch(till()));
    assert(await stampsOf('alice') === 11);
  });

  test('two free drinks can be redeemed one after the other', async () => {
    await assertSucceeds(redeemBatch(till()));
    await assertSucceeds(redeemBatch(till()));
    assert(await stampsOf('alice') === 3);
    await assertFails(redeemBatch(till())); // only 3 left
  });

  test('two free drinks at once: 16 stamps off', async () => {
    await assertSucceeds(redeemBatch(till(), { quantity: -16, profileChange: -16 }));
    assert(await stampsOf('alice') === 3);
  });

  test('cannot redeem more free drinks than they have', async () => {
    // 19 stamps = 2 free drinks, not 3.
    await assertFails(redeemBatch(till(), { quantity: -24, profileChange: -24 }));
  });

  test('only whole free drinks (multiples of 8)', async () => {
    await assertFails(redeemBatch(till(), { quantity: -12, profileChange: -12 }));
  });

  test('the owner can redeem too', async () => {
    await assertSucceeds(redeemBatch(db('boss'), { staffUid: 'boss' }));
  });

  test('not enough stamps → refused', async () => {
    await assertFails(redeemBatch(till(), { uid: 'bob' }));
  });

  test('customers cannot redeem (their own or anyone\'s)', async () => {
    await assertFails(redeemBatch(db('alice'), { staffUid: 'alice' }));
    await assertFails(redeemBatch(db('bob'), { uid: 'alice', staffUid: 'bob' }));
  });

  test('cannot redeem on a staff/owner account or your own', async () => {
    await assertFails(redeemBatch(till(), { uid: 'boss' }));
    await assertFails(redeemBatch(db('boss'), { uid: 'boss', staffUid: 'boss' }));
  });
});

describe('the redeem must add up', () => {
  test('taking fewer than 8 stamps is refused', async () => {
    await assertFails(redeemBatch(till(), { quantity: -1, profileChange: -1 }));
  });

  test('ledger and profile must agree', async () => {
    await assertFails(redeemBatch(till(), { quantity: -8, profileChange: -16 }));
  });

  test('a redeem cannot add stamps', async () => {
    await assertFails(redeemBatch(till(), { quantity: 8, profileChange: 8 }));
  });

  test('ledger entry or profile change missing → refused', async () => {
    await assertFails(redeemBatch(till(), { skipLedger: true }));
    await assertFails(redeemBatch(till(), { skipProfile: true }));
  });

  test('cannot change other profile fields at the same time', async () => {
    await assertFails(redeemBatch(till(), { extraProfile: { role: 'owner' } }));
  });

  test('must record who redeemed truthfully', async () => {
    await assertFails(redeemBatch(till(), { staffUid: 'boss' }));
  });

  test('unknown entry types are refused', async () => {
    await assertFails(redeemBatch(till(), { type: 'gift' }));
  });

  test('the same redeem id cannot be used twice', async () => {
    await assertSucceeds(redeemBatch(till(), { id: 'redeem-once' }));
    await assertFails(redeemBatch(till(), { id: 'redeem-once' }));
  });

  test('redeem entries can never be edited or deleted', async () => {
    await assertSucceeds(redeemBatch(till(), { id: 'redeem-x' }));
    await assertFails(updateDoc(doc(till(), 'stampLedger/redeem-x'), { quantity: 0 }));
    await assertFails(deleteDoc(doc(till(), 'stampLedger/redeem-x')));
  });
});
