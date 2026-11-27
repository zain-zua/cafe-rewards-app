// Tests for the users/{uid} and customerCodes/{code} rules in
// ../firestore.rules. Each test acts as a signed-in (or signed-out) user
// and checks the emulator allows or rejects the request.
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
  serverTimestamp,
  setDoc,
  updateDoc,
  writeBatch,
} from 'firebase/firestore';

let env;

const ALICE_CODE = 'K7QM3XRA';
const BOB_CODE = 'H4ZP9WNE';

// A valid new-customer profile, as AuthRepository.signUp writes it.
const newCustomer = (email, customerCode = ALICE_CODE) => ({
  email,
  role: 'customer',
  stampCount: 0,
  marketingOptIn: false,
  customerCode,
});

// Firestore client acting as a signed-in user with this uid and email.
const db = (uid, email = `${uid}@example.com`) =>
  env.authenticatedContext(uid, { email }).firestore();

// Writes a document directly, skipping the rules (test setup only).
const seed = (path, data) =>
  env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), path), data));

/**
 * Sign-up as the app does it: profile + customerCodes/{code} in one batch.
 * [codeData] lets a test tamper with the code document.
 */
const signUp = (firestore, uid, profile, codeData = { uid, createdAt: serverTimestamp() }) => {
  const batch = writeBatch(firestore);
  batch.set(doc(firestore, `users/${uid}`), profile);
  if (codeData) batch.set(doc(firestore, `customerCodes/${profile.customerCode}`), codeData);
  return batch.commit();
};

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-cafe-loyalty',
    firestore: { rules: readFileSync('../firestore.rules', 'utf8') },
  });
});

beforeEach(() => env.clearFirestore());

after(() => env.cleanup());

describe('sign-up (create)', () => {
  test('a user can create their own profile with its code', async () => {
    await assertSucceeds(signUp(db('alice'), 'alice', newCustomer('alice@example.com')));
  });

  test('name and createdAt are allowed', async () => {
    await assertSucceeds(
      signUp(db('alice'), 'alice', {
        ...newCustomer('alice@example.com'),
        name: 'Alice',
        createdAt: serverTimestamp(),
      }),
    );
  });

  test('cannot sign up as owner or staff', async () => {
    for (const role of ['owner', 'staff']) {
      await assertFails(
        signUp(db('alice'), 'alice', { ...newCustomer('alice@example.com'), role }),
      );
    }
  });

  test('cannot start with free stamps', async () => {
    await assertFails(
      signUp(db('alice'), 'alice', { ...newCustomer('alice@example.com'), stampCount: 8 }),
    );
  });

  test('email must match the signed-in account', async () => {
    await assertFails(signUp(db('alice'), 'alice', newCustomer('someone@else.com')));
  });

  test('cannot add unknown fields', async () => {
    await assertFails(
      signUp(db('alice'), 'alice', { ...newCustomer('alice@example.com'), isAdmin: true }),
    );
  });

  test("cannot create someone else's profile", async () => {
    await assertFails(signUp(db('alice'), 'bob', newCustomer('alice@example.com')));
  });

  test('signed-out users cannot create profiles', async () => {
    await assertFails(
      signUp(env.unauthenticatedContext().firestore(), 'alice', newCustomer('a@b.com')),
    );
  });
});

describe('customer codes', () => {
  test('a profile needs a code', async () => {
    const { customerCode, ...noCode } = newCustomer('alice@example.com');
    await assertFails(setDoc(doc(db('alice'), 'users/alice'), noCode));
  });

  test('the code document must be written in the same batch', async () => {
    await assertFails(signUp(db('alice'), 'alice', newCustomer('alice@example.com'), null));
  });

  test('codes must have the right format', async () => {
    for (const bad of ['short', 'K7QM3XR0', 'k7qm3xra', 'K7QM3XRAB']) {
      await assertFails(
        signUp(db('alice'), 'alice', newCustomer('alice@example.com', bad)),
      );
    }
  });

  test("cannot take a code that's already someone else's", async () => {
    await seed(`customerCodes/${ALICE_CODE}`, { uid: 'bob' });
    await assertFails(signUp(db('alice'), 'alice', newCustomer('alice@example.com')));
  });

  test('the code document must point to yourself', async () => {
    await assertFails(
      signUp(db('alice'), 'alice', newCustomer('alice@example.com'), {
        uid: 'bob',
        createdAt: serverTimestamp(),
      }),
    );
  });

  test('cannot claim a spare code that is not on your profile', async () => {
    await seed('users/alice', newCustomer('alice@example.com'));
    await assertFails(
      setDoc(doc(db('alice'), `customerCodes/${BOB_CODE}`), {
        uid: 'alice',
        createdAt: serverTimestamp(),
      }),
    );
  });

  test('cannot change your code once you have one', async () => {
    await seed('users/alice', newCustomer('alice@example.com'));
    await seed(`customerCodes/${ALICE_CODE}`, { uid: 'alice' });
    const firestore = db('alice');
    const batch = writeBatch(firestore);
    batch.update(doc(firestore, 'users/alice'), { customerCode: BOB_CODE });
    batch.set(doc(firestore, `customerCodes/${BOB_CODE}`), {
      uid: 'alice',
      createdAt: serverTimestamp(),
    });
    await assertFails(batch.commit());
  });

  test('an older profile without a code can add one, once', async () => {
    const { customerCode, ...noCode } = newCustomer('alice@example.com');
    await seed('users/alice', noCode);
    const firestore = db('alice');
    const batch = writeBatch(firestore);
    batch.update(doc(firestore, 'users/alice'), { customerCode: ALICE_CODE });
    batch.set(doc(firestore, `customerCodes/${ALICE_CODE}`), {
      uid: 'alice',
      createdAt: serverTimestamp(),
    });
    await assertSucceeds(batch.commit());
  });

  test('staff and owner can look up a code; customers cannot', async () => {
    await seed(`customerCodes/${ALICE_CODE}`, { uid: 'alice' });
    await seed('users/till', { ...newCustomer('till@example.com', BOB_CODE), role: 'staff' });
    await seed('users/boss', { ...newCustomer('boss@example.com', BOB_CODE), role: 'owner' });
    await seed('users/bob', newCustomer('bob@example.com', BOB_CODE));

    await assertSucceeds(getDoc(doc(db('till'), `customerCodes/${ALICE_CODE}`)));
    await assertSucceeds(getDoc(doc(db('boss'), `customerCodes/${ALICE_CODE}`)));
    await assertFails(getDoc(doc(db('bob'), `customerCodes/${ALICE_CODE}`)));
  });

  test('codes cannot be overwritten; only their owner can delete one', async () => {
    await seed(`customerCodes/${ALICE_CODE}`, { uid: 'alice' });
    await assertFails(
      setDoc(doc(db('alice'), `customerCodes/${ALICE_CODE}`), { uid: 'alice' }),
    );
    await assertFails(deleteDoc(doc(db('bob'), `customerCodes/${ALICE_CODE}`)));
    await assertSucceeds(deleteDoc(doc(db('alice'), `customerCodes/${ALICE_CODE}`)));
  });
});

describe('reading profiles', () => {
  beforeEach(() => seed('users/bob', newCustomer('bob@example.com', BOB_CODE)));

  test('a user can read their own profile', async () => {
    await seed('users/alice', newCustomer('alice@example.com'));
    await assertSucceeds(getDoc(doc(db('alice'), 'users/alice')));
  });

  test("a user cannot read someone else's profile", async () => {
    await assertFails(getDoc(doc(db('alice'), 'users/bob')));
  });

  test('signed-out users cannot read profiles', async () => {
    await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'users/bob')));
  });
});

describe('editing profiles (update)', () => {
  beforeEach(() => seed('users/alice', newCustomer('alice@example.com')));

  test('can change marketing choice and name', async () => {
    await assertSucceeds(
      updateDoc(doc(db('alice'), 'users/alice'), { marketingOptIn: true, name: 'Alice' }),
    );
  });

  test('cannot promote yourself to owner', async () => {
    await assertFails(updateDoc(doc(db('alice'), 'users/alice'), { role: 'owner' }));
  });

  test('cannot give yourself stamps', async () => {
    await assertFails(updateDoc(doc(db('alice'), 'users/alice'), { stampCount: 100 }));
  });

  test('cannot change your email field', async () => {
    await assertFails(updateDoc(doc(db('alice'), 'users/alice'), { email: 'new@example.com' }));
  });

  test("cannot edit someone else's profile", async () => {
    await seed('users/bob', newCustomer('bob@example.com', BOB_CODE));
    await assertFails(updateDoc(doc(db('alice'), 'users/bob'), { marketingOptIn: true }));
  });
});

describe('deleting and other collections', () => {
  test("a customer can delete their own profile, not anyone else's", async () => {
    await seed('users/alice', newCustomer('alice@example.com'));
    await seed('users/bob', newCustomer('bob@example.com', BOB_CODE));
    await assertFails(deleteDoc(doc(db('alice'), 'users/bob')));
    await assertSucceeds(deleteDoc(doc(db('alice'), 'users/alice')));
  });

  test('owner and staff accounts cannot be deleted from the app', async () => {
    await seed('users/boss', { ...newCustomer('boss@example.com', BOB_CODE), role: 'owner' });
    await seed('users/till', { ...newCustomer('till@example.com', BOB_CODE), role: 'staff' });
    await assertFails(deleteDoc(doc(db('boss'), 'users/boss')));
    await assertFails(deleteDoc(doc(db('till'), 'users/till')));
  });

  test("a customer can delete their own day counters, not others'", async () => {
    await seed('users/alice/days/2026-11-25', { stamps: 3 });
    await seed('users/bob/days/2026-11-25', { stamps: 1 });
    await assertSucceeds(deleteDoc(doc(db('alice'), 'users/alice/days/2026-11-25')));
    await assertFails(deleteDoc(doc(db('alice'), 'users/bob/days/2026-11-25')));
  });

  test('every other collection is denied', async () => {
    await assertFails(setDoc(doc(db('alice'), 'stampLedger/x'), { uid: 'alice' }));
    await assertFails(getDoc(doc(db('alice'), 'notACollection/x')));
  });
});
