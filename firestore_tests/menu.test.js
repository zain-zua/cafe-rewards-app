// Tests for the menu rules: the owner edits menuCategories and menuItems,
// every signed-in user reads them, the public website reads what's on
// sale, and every field is checked.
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

const latte = (extra = {}) => ({
  name: 'Latte',
  description: 'Double shot, steamed milk',
  pricePence: 320,
  categoryId: 'hot',
  available: true,
  sortOrder: 1,
  allergens: ['milk'],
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
  await seed('menuCategories/hot', { name: 'Hot drinks', sortOrder: 1 });
  await seed('menuItems/latte', latte({ updatedAt: null }));
});

after(() => env.cleanup());

describe('who can do what', () => {
  test('signed-in customers can read the menu', async () => {
    await assertSucceeds(getDoc(doc(db('alice'), 'menuCategories/hot')));
    await assertSucceeds(getDoc(doc(db('alice'), 'menuItems/latte')));
  });

  describe('signed-out visitors (the café website)', () => {
    const visitor = () => env.unauthenticatedContext().firestore();

    beforeEach(() => seed('menuItems/pumpkin', latte({ name: 'Pumpkin latte', available: false, updatedAt: null })));

    test('can read the categories and items on sale', async () => {
      await assertSucceeds(getDoc(doc(visitor(), 'menuCategories/hot')));
      await assertSucceeds(getDocs(collection(visitor(), 'menuCategories')));
      await assertSucceeds(getDoc(doc(visitor(), 'menuItems/latte')));
      await assertSucceeds(getDocs(query(collection(visitor(), 'menuItems'), where('available', '==', true))));
    });

    test('cannot read hidden items', async () => {
      await assertFails(getDoc(doc(visitor(), 'menuItems/pumpkin')));
      // A query that could return hidden items is refused as a whole.
      await assertFails(getDocs(collection(visitor(), 'menuItems')));
    });

    test('cannot change anything', async () => {
      await assertFails(setDoc(doc(visitor(), 'menuItems/free'), latte({ pricePence: 0 })));
      await assertFails(updateDoc(doc(visitor(), 'menuItems/latte'), { pricePence: 1 }));
      await assertFails(setDoc(doc(visitor(), 'menuCategories/x'), { name: 'X', sortOrder: 9 }));
    });

    test('signed-in customers still see hidden items (the app filters them)', async () => {
      await assertSucceeds(getDoc(doc(db('alice'), 'menuItems/pumpkin')));
    });
  });

  test('the owner can add, edit and delete items and categories', async () => {
    const boss = db('boss');
    await assertSucceeds(setDoc(doc(boss, 'menuCategories/cold'), { name: 'Cold drinks', sortOrder: 2 }));
    await assertSucceeds(setDoc(doc(boss, 'menuItems/flat-white'), latte({ name: 'Flat white' })));
    await assertSucceeds(updateDoc(doc(boss, 'menuItems/latte'), { pricePence: 340, updatedAt: serverTimestamp() }));
    await assertSucceeds(deleteDoc(doc(boss, 'menuItems/latte')));
    await assertSucceeds(deleteDoc(doc(boss, 'menuCategories/cold')));
  });

  test('customers and staff cannot change the menu', async () => {
    for (const uid of ['alice', 'till']) {
      await assertFails(setDoc(doc(db(uid), 'menuItems/free'), latte({ pricePence: 0 })));
      await assertFails(updateDoc(doc(db(uid), 'menuItems/latte'), { pricePence: 1 }));
      await assertFails(deleteDoc(doc(db(uid), 'menuItems/latte')));
      await assertFails(setDoc(doc(db(uid), 'menuCategories/x'), { name: 'X', sortOrder: 9 }));
    }
  });
});

describe('items must be sensible', () => {
  const tryItem = (extra) => setDoc(doc(db('boss'), 'menuItems/new'), latte(extra));

  test('a valid item without optional fields is fine', async () => {
    await assertSucceeds(
      setDoc(doc(db('boss'), 'menuItems/plain'), {
        name: 'Tea', pricePence: 250, categoryId: 'hot', available: true, sortOrder: 2,
      }),
    );
  });

  test('name: required, not empty, at most 60 characters', async () => {
    await assertFails(tryItem({ name: '' }));
    await assertFails(tryItem({ name: 'x'.repeat(61) }));
    await assertFails(tryItem({ name: 42 }));
  });

  test('price: whole pence from 0 to £1,000', async () => {
    await assertFails(tryItem({ pricePence: -1 }));
    await assertFails(tryItem({ pricePence: 3.2 }));
    await assertFails(tryItem({ pricePence: 100001 }));
    await assertFails(tryItem({ pricePence: '320' }));
    await assertSucceeds(tryItem({ pricePence: 0 }));
  });

  test('description at most 200 characters', async () => {
    await assertFails(tryItem({ description: 'x'.repeat(201) }));
  });

  test('allergens: only the UK 14', async () => {
    await assertSucceeds(tryItem({ allergens: ['milk', 'gluten', 'nuts'] }));
    await assertFails(tryItem({ allergens: ['milk', 'pineapple'] }));
    await assertFails(tryItem({ allergens: 'milk' }));
  });

  test('available must be true/false; no unknown fields', async () => {
    await assertFails(tryItem({ available: 'yes' }));
    await assertFails(tryItem({ photoUrl: 'https://example.com/x.jpg' }));
  });

  test('updatedAt must be the server time', async () => {
    await assertFails(tryItem({ updatedAt: new Date('2020-01-01') }));
  });

  test('categories: a name of 1 to 40 characters and a number for order', async () => {
    const boss = db('boss');
    await assertFails(setDoc(doc(boss, 'menuCategories/x'), { name: '', sortOrder: 1 }));
    await assertFails(setDoc(doc(boss, 'menuCategories/x'), { name: 'x'.repeat(41), sortOrder: 1 }));
    await assertFails(setDoc(doc(boss, 'menuCategories/x'), { name: 'Food', sortOrder: 'first' }));
    await assertFails(setDoc(doc(boss, 'menuCategories/x'), { name: 'Food', sortOrder: 1, colour: 'red' }));
  });
});
