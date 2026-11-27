// Tests for the offers rules: the owner writes promos, every signed-in
// user reads them, the public website reads the ones switched on, and
// every field is checked.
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
  getDocs,
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
  where,
} from 'firebase/firestore';

let env;

const db = (uid) => env.authenticatedContext(uid, { email: `${uid}@example.com` }).firestore();

const seed = (path, data) =>
  env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), path), data));

const offer = (extra = {}) => ({
  title: '2-for-1 lattes before 10am',
  description: 'Bring a friend, Monday to Friday.',
  active: true,
  endsOn: '2026-12-24',
  updatedAt: serverTimestamp(),
  ...extra,
});

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-cafe-loyalty',
    firestore: { rules: readFileSync('../firestore.rules', 'utf8') },
  });
});

beforeEach(async () => {
  await env.clearFirestore();
  await seed('users/boss', { role: 'owner' });
  await seed('users/till', { role: 'staff' });
  await seed('users/alice', { role: 'customer' });
  await seed('promos/xmas', offer({ updatedAt: null }));
});

after(() => env.cleanup());

describe('who can do what', () => {
  test('signed-in customers can read every offer, hidden ones too', async () => {
    await seed('promos/hidden', offer({ active: false, updatedAt: null }));
    await assertSucceeds(getDoc(doc(db('alice'), 'promos/xmas')));
    await assertSucceeds(getDoc(doc(db('alice'), 'promos/hidden')));
  });

  describe('signed-out visitors (the café website)', () => {
    const visitor = () => env.unauthenticatedContext().firestore();

    beforeEach(() => seed('promos/hidden', offer({ active: false, updatedAt: null })));

    test('can read offers that are switched on', async () => {
      await assertSucceeds(getDoc(doc(visitor(), 'promos/xmas')));
      await assertSucceeds(getDocs(query(collection(visitor(), 'promos'), where('active', '==', true))));
    });

    test('cannot read hidden offers', async () => {
      await assertFails(getDoc(doc(visitor(), 'promos/hidden')));
      // A query that could return hidden offers is refused as a whole.
      await assertFails(getDocs(collection(visitor(), 'promos')));
    });

    test('cannot change anything', async () => {
      await assertFails(setDoc(doc(visitor(), 'promos/fake'), offer()));
      await assertFails(updateDoc(doc(visitor(), 'promos/xmas'), { active: false }));
      await assertFails(deleteDoc(doc(visitor(), 'promos/xmas')));
    });
  });

  test('the owner can add, edit and delete offers', async () => {
    const boss = db('boss');
    await assertSucceeds(setDoc(doc(boss, 'promos/new'), offer()));
    await assertSucceeds(updateDoc(doc(boss, 'promos/xmas'), { active: false, updatedAt: serverTimestamp() }));
    await assertSucceeds(deleteDoc(doc(boss, 'promos/xmas')));
  });

  test('customers and staff cannot change offers', async () => {
    for (const uid of ['alice', 'till']) {
      await assertFails(setDoc(doc(db(uid), 'promos/fake'), offer()));
      await assertFails(updateDoc(doc(db(uid), 'promos/xmas'), { active: false }));
      await assertFails(deleteDoc(doc(db(uid), 'promos/xmas')));
    }
  });
});

describe('offers must be sensible', () => {
  const tryOffer = (extra) => setDoc(doc(db('boss'), 'promos/new'), offer(extra));

  test('no end date and no description is fine', async () => {
    await assertSucceeds(
      setDoc(doc(db('boss'), 'promos/simple'), { title: 'Free cookie', active: true }),
    );
  });

  test('title: required, 1 to 60 characters', async () => {
    await assertFails(tryOffer({ title: '' }));
    await assertFails(tryOffer({ title: 'x'.repeat(61) }));
  });

  test('description at most 200 characters', async () => {
    await assertFails(tryOffer({ description: 'x'.repeat(201) }));
  });

  test('end date must be YYYY-MM-DD', async () => {
    await assertFails(tryOffer({ endsOn: '24/12/2026' }));
    await assertFails(tryOffer({ endsOn: 20261224 }));
  });

  test('active must be true/false; no unknown fields', async () => {
    await assertFails(tryOffer({ active: 'yes' }));
    await assertFails(tryOffer({ imageUrl: 'https://example.com/a.png' }));
  });
});
