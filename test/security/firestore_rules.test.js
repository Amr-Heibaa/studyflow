// Firestore Security Rules tests — SF-002 (SFP-6).
//
// Runs against the Firestore Emulator with the demo project "demo-studyflow",
// so it can never reach the cloud project. Start with:  npm test
// (see docs/GETTING_STARTED.md). Uses only throw-away emulator data.

import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, it } from 'node:test';

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  collection,
  setDoc,
  updateDoc,
} from 'firebase/firestore';

// Optional local-only baseline file for the PR A equivalence run.
const RULES_PATH = process.env.STUDYFLOW_TEST_RULES_PATH
  ?? new URL('../../firestore.rules', import.meta.url);

// The approved subcollections under /users/{uid} (docs/DATABASE_DESIGN.md).
const ALLOWED_COLLECTIONS = [
  'courses',
  'tasks',
  'classes',
  'availability',
  'availabilityOverrides',
  'studySessions',
  'studyLogs',
  'settings',
  'plannerState',
];

// Collections whose owner writes are not yet validated. studyLogs is
// create-only and bound to the recording transaction (SFP-59, D-053); its
// owner cases live in study_log_rules.test.js.
const FREE_WRITE_COLLECTIONS = ALLOWED_COLLECTIONS.filter(
  (name) => name !== 'studyLogs',
);

const ALICE = 'alice';
const BOB = 'bob';

let testEnv;

/** Firestore as seen by a signed-in user, or by a signed-out client. */
const asUser = (uid) => testEnv.authenticatedContext(uid).firestore();
const signedOut = () => testEnv.unauthenticatedContext().firestore();

/** Seeds data with rules disabled (setup only, not under test). */
async function seed(path, data) {
  await testEnv.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), path), data);
  });
}

before(async () => {
  testEnv = await initializeTestEnvironment({
    projectId: 'demo-studyflow',
    firestore: { rules: readFileSync(RULES_PATH, 'utf8') },
  });
});

after(async () => {
  await testEnv?.cleanup();
});

beforeEach(async () => {
  await testEnv.clearFirestore();
  await seed(`users/${BOB}`, { fullName: 'Bob (emulator test data)' });
  await seed(`users/${BOB}/tasks/t1`, { title: 'Bob task' });
});

describe('signed-out client is denied', () => {
  it('cannot read a profile', async () => {
    await assertFails(getDoc(doc(signedOut(), `users/${BOB}`)));
  });

  it('cannot create a profile', async () => {
    await assertFails(
      setDoc(doc(signedOut(), 'users/anyone'), { fullName: 'x' }),
    );
  });

  it('cannot read another student\'s subcollection', async () => {
    await assertFails(getDoc(doc(signedOut(), `users/${BOB}/tasks/t1`)));
  });

  it('cannot write into a subcollection', async () => {
    await assertFails(
      setDoc(doc(signedOut(), `users/${BOB}/tasks/t2`), { title: 'x' }),
    );
  });
});

describe('another signed-in student is denied', () => {
  it('cannot read someone else\'s profile', async () => {
    await assertFails(getDoc(doc(asUser(ALICE), `users/${BOB}`)));
  });

  it('cannot update someone else\'s profile', async () => {
    await assertFails(
      updateDoc(doc(asUser(ALICE), `users/${BOB}`), { fullName: 'hacked' }),
    );
  });

  it('cannot read someone else\'s task', async () => {
    await assertFails(getDoc(doc(asUser(ALICE), `users/${BOB}/tasks/t1`)));
  });

  it('cannot list someone else\'s tasks', async () => {
    await assertFails(getDocs(collection(asUser(ALICE), `users/${BOB}/tasks`)));
  });

  it('cannot write into someone else\'s subcollections', async () => {
    for (const name of ALLOWED_COLLECTIONS) {
      await assertFails(
        setDoc(doc(asUser(ALICE), `users/${BOB}/${name}/x`), { v: 1 }),
      );
    }
  });

  it('cannot delete someone else\'s task', async () => {
    await assertFails(deleteDoc(doc(asUser(ALICE), `users/${BOB}/tasks/t1`)));
  });
});

describe('owner can use their own data', () => {
  it('can create, read and update their profile', async () => {
    const db = asUser(ALICE);
    const profile = doc(db, `users/${ALICE}`);
    await assertSucceeds(setDoc(profile, { fullName: 'Alice (emulator)' }));
    await assertSucceeds(getDoc(profile));
    await assertSucceeds(updateDoc(profile, { onboardingCompleted: true }));
  });

  it('can write and read every approved subcollection', async () => {
    const db = asUser(ALICE);
    for (const name of FREE_WRITE_COLLECTIONS) {
      const ref = doc(db, `users/${ALICE}/${name}/doc1`);
      await assertSucceeds(setDoc(ref, { v: 1 }));
      await assertSucceeds(getDoc(ref));
    }
  });

  it('can list their own tasks', async () => {
    await seed(`users/${ALICE}/tasks/a1`, { title: 'Alice task' });
    await assertSucceeds(
      getDocs(collection(asUser(ALICE), `users/${ALICE}/tasks`)),
    );
  });
});

describe('deny by default', () => {
  it('owner cannot delete their profile document', async () => {
    await seed(`users/${ALICE}`, { fullName: 'Alice' });
    await assertFails(deleteDoc(doc(asUser(ALICE), `users/${ALICE}`)));
  });

  it('owner cannot write an unknown subcollection', async () => {
    await assertFails(
      setDoc(doc(asUser(ALICE), `users/${ALICE}/secrets/x`), { v: 1 }),
    );
  });

  it('owner cannot write deeper than one subcollection level', async () => {
    await assertFails(
      setDoc(doc(asUser(ALICE), `users/${ALICE}/tasks/t1/notes/n1`), { v: 1 }),
    );
  });

  it('signed-in user cannot touch paths outside /users', async () => {
    const db = asUser(ALICE);
    await assertFails(getDoc(doc(db, 'admin/config')));
    await assertFails(setDoc(doc(db, 'publicData/x'), { v: 1 }));
  });

  it('signed-in user cannot list all users', async () => {
    await assertFails(getDocs(collection(asUser(ALICE), 'users')));
  });
});

// SFP-39 PR A: characterize the SF-002 policy before and after splitting
// the wildcard match. Arbitrary payloads and owner deletes intentionally
// remain permitted here; PR B/PR C replace these assertions where hardened.
// SFP-59 (PR C) replaced the studyLogs owner case: see
// study_log_rules.test.js. Cross-owner and signed-out denial stays for all.
describe('per-collection baseline equivalence', () => {
  for (const name of FREE_WRITE_COLLECTIONS) {
    it(`preserves owner CRUD and list for ${name}`, async () => {
      const db = asUser(ALICE);
      const parent = collection(db, `users/${ALICE}/${name}`);
      const ref = doc(parent, 'arbitrary-doc');
      await assertSucceeds(setDoc(ref, { arbitrary: true }));
      await assertSucceeds(getDoc(ref));
      await assertSucceeds(getDocs(parent));
      await assertSucceeds(updateDoc(ref, { arbitrary: 'changed' }));
      await assertSucceeds(deleteDoc(ref));
    });
  }

  for (const name of ALLOWED_COLLECTIONS) {
    it(`denies signed-out and cross-owner CRUD and list for ${name}`, async () => {
      const path = `users/${BOB}/${name}`;
      await seed(`${path}/existing`, { sample: true });
      for (const db of [signedOut(), asUser(ALICE)]) {
        const parent = collection(db, path);
        const ref = doc(parent, 'existing');
        await assertFails(getDoc(ref));
        await assertFails(getDocs(parent));
        await assertFails(setDoc(doc(parent, 'new-doc'), { sample: true }));
        await assertFails(updateDoc(ref, { sample: false }));
        await assertFails(deleteDoc(ref));
      }
    });
  }

  it('denies owner reads, lists, creates, updates and deletes on unapproved paths', async () => {
    const db = asUser(ALICE);
    for (const path of [
      `users/${ALICE}/unknown`,
      `users/${ALICE}/tasks/task1/nested`,
      'outside',
    ]) {
      await seed(`${path}/existing`, { sample: true });
      const parent = collection(db, path);
      const ref = doc(parent, 'existing');
      await assertFails(getDoc(ref));
      await assertFails(getDocs(parent));
      await assertFails(setDoc(doc(parent, 'new-doc'), { sample: true }));
      await assertFails(updateDoc(ref, { sample: false }));
      await assertFails(deleteDoc(ref));
    }
  });
});
