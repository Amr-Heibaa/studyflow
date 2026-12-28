// Firestore Security Rules tests — SF-002 (SFP-6).
//
// Runs against the Firestore Emulator with the demo project "demo-studyflow",
// so it can never reach the cloud project. Start with:  npm test
// (see docs/GETTING_STARTED.md). Uses only throw-away emulator data.

import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';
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
  writeBatch,
  Timestamp,
} from 'firebase/firestore';

const RULES_PATH = new URL('../../firestore.rules', import.meta.url);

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

  it('can read every approved subcollection', async () => {
    const db = asUser(ALICE);
    for (const name of ALLOWED_COLLECTIONS) {
      const ref = doc(db, `users/${ALICE}/${name}/doc1`);
      await seed(ref.path, { v: 1 });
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

// SFP-39 PR B: owner reads remain permitted; write contracts are tested below.
describe('per-collection owner isolation', () => {
  for (const name of ALLOWED_COLLECTIONS) {
    it(`preserves owner read and list for ${name}`, async () => {
      const db = asUser(ALICE);
      const parent = collection(db, `users/${ALICE}/${name}`);
      const ref = doc(parent, 'arbitrary-doc');
      await seed(ref.path, { arbitrary: true });
      await assertSucceeds(getDoc(ref));
      await assertSucceeds(getDocs(parent));


    });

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

// PR B: canonical documents use the serializers' exact field set.
const stamp = Timestamp.fromMillis(1798358400000);
const later = Timestamp.fromMillis(1798444800000);
const initialState = () => ({planRevision: 0, inputRevision: 0,
  generatedFromInputRevision: 0, horizonStart: null, horizonEnd: null, lastAcceptedAt: null});
const courseData = (patch = {}) => ({name: 'Databases', code: 'CSC301', instructor: null,
  creditHours: 3, difficulty: 'medium', color: '#635BDB', isArchived: false,
  createdAt: stamp, updatedAt: stamp, archivedAt: null, ...patch});
const taskData = (patch = {}) => ({courseId: 'c1', title: 'Assignment', description: null,
  type: 'assignment', deadline: later, priority: 'high', estimatedMinutes: 60,
  remainingMinutes: 60, status: 'pending', source: 'manual', createdAt: stamp,
  updatedAt: stamp, completedAt: null, deletedAt: null, ...patch});
const ownRef = (db, path) => doc(db, `users/${ALICE}/${path}`);
async function seedAcademic(task = taskData(), course = courseData()) {
  await seed(`users/${ALICE}/plannerState/current`, initialState());
  await seed(`users/${ALICE}/courses/c1`, course);
  await seed(`users/${ALICE}/tasks/t1`, task);
}
async function mutate(db, path, data, revision = 1, create = false) {
  const b = writeBatch(db);
  if (create) b.set(ownRef(db, path), data);
  else b.update(ownRef(db, path), data);
  b.update(ownRef(db, 'plannerState/current'), {inputRevision: revision});
  return b.commit();
}

describe('SFP-39 PR B academic lifecycle', () => {
  it('allows initial planner state and valid course create without a revision', async () => {
    const db = asUser(ALICE);
    await assertSucceeds(setDoc(ownRef(db, 'plannerState/current'), initialState()));
    await assertSucceeds(setDoc(ownRef(db, 'courses/c1'), courseData()));
    await assertSucceeds(updateDoc(ownRef(db, 'courses/c1'), {name: 'Renamed'}));
  });
  for (const [name, patch] of Object.entries({extra: {extra: true}, name: {name: ''}, difficulty: {difficulty: 'impossible'}, color: {color: 'red'}, credits: {creditHours: 0}, archive: {isArchived: true}})) {
    it(`rejects invalid course ${name}`, async () => {
      await assertFails(setDoc(ownRef(asUser(ALICE), 'courses/c1'), courseData(patch)));
    });
  }
  it('requires atomic revision for difficulty, archive and restore; forbids hard delete', async () => {
    await seedAcademic(); const db = asUser(ALICE); const ref = ownRef(db, 'courses/c1');
    await assertFails(updateDoc(ref, {difficulty: 'hard'}));
    await assertSucceeds(mutate(db, 'courses/c1', {difficulty: 'hard'}));
    await assertFails(updateDoc(ref, {isArchived: true, archivedAt: later}));
    await assertSucceeds(mutate(db, 'courses/c1', {isArchived: true, archivedAt: later, updatedAt: later}, 2));
    await assertFails(updateDoc(ref, {archivedAt: stamp}));
    await assertSucceeds(mutate(db, 'courses/c1', {isArchived: false, archivedAt: null, updatedAt: later}, 3));
    await assertFails(deleteDoc(ref));
  });
  for (const [name, patch] of Object.entries({extra: {extra: true}, title: {title: ''}, type: {type: 'invalid'}, priority: {priority: 'urgent'}, status: {status: 'overdue'}, source: {source: 'unknown'}, deadline: {deadline: 'tomorrow'}, estimate: {estimatedMinutes: 0}, remaining: {remainingMinutes: -1}, reference: {courseId: 'missing'}, deleted: {deletedAt: stamp}, completed: {status: 'completed', completedAt: stamp, remainingMinutes: 0}})) {
    it(`rejects invalid task ${name} even in a revision batch`, async () => {
      await seedAcademic(); const db = asUser(ALICE);
      await assertFails(mutate(db, 'tasks/new', taskData(patch), 1, true));
      const state = (await getDoc(ownRef(db, 'plannerState/current'))).data();
      if (state.inputRevision !== 0) throw new Error('Rejected batch changed revision');
    });
  }
  it('requires atomic task mutation, preserves progress and completed/soft-deleted history', async () => {
    await seedAcademic(taskData({remainingMinutes: 40})); const db = asUser(ALICE);
    const ref = ownRef(db, 'tasks/t1');
    await assertFails(updateDoc(ref, {title: 'Changed'}));
    await assertSucceeds(mutate(db, 'tasks/t1', {estimatedMinutes: 100, remainingMinutes: 80}));
    await assertFails(mutate(db, 'tasks/t1', {estimatedMinutes: 110, remainingMinutes: 110}, 2));
    await assertFails(mutate(db, 'tasks/t1', {createdAt: later, updatedAt: later}, 2));
    await assertFails(mutate(db, 'tasks/t1', {status: 'completed', completedAt: later, remainingMinutes: 1}, 2));
    await assertSucceeds(mutate(db, 'tasks/t1', {status: 'completed', completedAt: later, remainingMinutes: 0, updatedAt: later}, 2));
    await assertSucceeds(mutate(db, 'tasks/t1', {title: 'Completed edit', estimatedMinutes: 120}, 3));
    await assertFails(mutate(db, 'tasks/t1', {status: 'pending', completedAt: null}, 4));
    await assertFails(mutate(db, 'tasks/t1', {completedAt: stamp}, 4));
    await assertSucceeds(mutate(db, 'tasks/t1', {deletedAt: later, updatedAt: later}, 4));
    await assertFails(mutate(db, 'tasks/t1', {deletedAt: null}, 5));
    await assertFails(deleteDoc(ref));
  });
  it('allows existing logging workload update in an archived course, but not a normal edit', async () => {
    await seedAcademic(taskData(), courseData({isArchived: true, archivedAt: stamp}));
    const db = asUser(ALICE);
    await assertFails(mutate(db, 'tasks/t1', {title: 'Illegal edit'}));
    const b = writeBatch(db);
    const recordedAt = Timestamp.now();
    b.set(ownRef(db, 'studyLogs/log'), {taskId: 't1', courseId: 'c1', actualMinutes: 20, sessionId: null, studiedAt: recordedAt, method: 'manual', notes: null, createdAt: recordedAt});
    b.update(ownRef(db, 'tasks/t1'), {remainingMinutes: 40, updatedAt: later});
    b.update(ownRef(db, 'plannerState/current'), {inputRevision: 1, lastStudyLogId: 'log'});
    await assertSucceeds(b.commit());
  });
  it('denies planner state deletes, extra fields, reset and jumps while allowing bounded +1', async () => {
    await seedAcademic(); const db = asUser(ALICE); const ref = ownRef(db, 'plannerState/current');
    await assertFails(updateDoc(ref, {inputRevision: 2}));
    await assertFails(updateDoc(ref, {inputRevision: '1'}));
    await assertFails(updateDoc(ref, {extra: 1}));
    await assertSucceeds(updateDoc(ref, {inputRevision: 1}));
    await assertFails(updateDoc(ref, {inputRevision: 0}));
    await assertFails(setDoc(ref, initialState()));
    await assertFails(deleteDoc(ref));
    await assertFails(setDoc(ownRef(db, 'plannerState/other'), initialState()));
  });
  it('allows legal plan acceptance without bumping input revision but rejects forged state metadata', async () => {
    await seedAcademic(); const db = asUser(ALICE); const ref = ownRef(db, 'plannerState/current');
    await assertFails(updateDoc(ref, {generatedFromInputRevision: 1}));
    await assertFails(updateDoc(ref, {planRevision: 1}));
    await assertSucceeds(updateDoc(ref, {planRevision: 1, generatedFromInputRevision: 0,
      horizonStart: stamp, horizonEnd: later, lastAcceptedAt: stamp}));
    await assertFails(updateDoc(ref, {horizonEnd: stamp}));
  });
});


const sessionData = (patch = {}) => ({
  taskId: 't1', courseId: 'c1', startAt: stamp,
  endAt: Timestamp.fromMillis(stamp.toMillis() + 30 * 60000),
  plannedMinutes: 30, status: 'planned', isPinned: false, planRevision: 1,
  createdAt: stamp, updatedAt: stamp, ...patch
});
async function completeWithLog(db, sessionId, revision) {
  const recordedAt = Timestamp.now();
  const logId = 'session_' + sessionId;
  const b = writeBatch(db);
  b.set(ownRef(db, 'studyLogs/' + logId), {taskId: 't1', courseId: 'c1',
    actualMinutes: 20, sessionId, studiedAt: recordedAt, method: 'timer', notes: null, createdAt: recordedAt});
  b.update(ownRef(db, 'tasks/t1'), {remainingMinutes: 40, updatedAt: recordedAt});
  b.update(ownRef(db, 'studySessions/' + sessionId), {status: 'completed', updatedAt: recordedAt});
  b.update(ownRef(db, 'plannerState/current'), {inputRevision: revision, lastStudyLogId: logId});
  return b.commit();
}
const acceptedState = (revision = 1, input = 0) => ({
  planRevision: revision, inputRevision: input, generatedFromInputRevision: input,
  horizonStart: stamp, horizonEnd: later, lastAcceptedAt: stamp
});

describe('SFP-39 PR B revision fences and compatibility', () => {
  it('supports valid task creation and moves to an active course; rejects foreign or archived references', async () => {
    await seedAcademic();
    await seed('users/' + BOB + '/courses/foreign', courseData());
    await seed('users/' + ALICE + '/courses/archived', courseData({isArchived: true, archivedAt: stamp}));
    await seed('users/' + ALICE + '/courses/active', courseData());
    const db = asUser(ALICE);
    for (const id of ['foreign', 'archived', '']) {
      await assertFails(mutate(db, 'tasks/new', taskData({courseId: id}), 1, true));
    }
    await assertFails(setDoc(ownRef(db, 'tasks/new'), taskData()));
    await assertSucceeds(mutate(db, 'tasks/new', taskData(), 1, true));
    await assertSucceeds(mutate(db, 'tasks/new', {courseId: 'active'}, 2));
    await assertFails(mutate(db, 'tasks/new', {courseId: 'archived'}, 3));
  });
  it('allows nullable course fields and rejects whitespace and wrong numeric types', async () => {
    const db = asUser(ALICE);
    await assertSucceeds(setDoc(ownRef(db, 'courses/c'), courseData({code: null, creditHours: null})));
    await assertFails(setDoc(ownRef(db, 'courses/blank'), courseData({name: '  \n  '})));
    await assertFails(setDoc(ownRef(db, 'courses/fraction'), courseData({creditHours: 1.5})));
  });
  it('does not let archived tasks bypass lifecycle via a combined delete or complete', async () => {
    await seedAcademic(taskData(), courseData({isArchived: true, archivedAt: stamp}));
    const db = asUser(ALICE);
    await assertFails(mutate(db, 'tasks/t1', {deletedAt: later, updatedAt: later, title: 'tampered'}));
    await assertFails(mutate(db, 'tasks/t1', {status: 'completed', completedAt: later, remainingMinutes: 0, updatedAt: later, title: 'tampered'}));
    await assertSucceeds(mutate(db, 'tasks/t1', {status: 'completed', completedAt: later, remainingMinutes: 0, updatedAt: later}));
    await assertSucceeds(mutate(db, 'tasks/t1', {deletedAt: later, updatedAt: later}, 2));
  });
  it('rejects a missing required field and revision plus two in the same batch', async () => {
    await seedAcademic();
    const db = asUser(ALICE);
    const missing = taskData(); delete missing.source;
    await assertFails(mutate(db, 'tasks/new', missing, 1, true));
    await assertFails(mutate(db, 'tasks/new', taskData(), 2, true));
    const state = (await getDoc(ownRef(db, 'plannerState/current'))).data();
    if (state.inputRevision !== 0) throw new Error('failed mutation advanced revision');
  });
  it('requires revision changes for timezone, not name-only edits', async () => {
    await seedAcademic();
    await seed('users/' + ALICE, {fullName: 'Alice', timeZone: 'Africa/Cairo'});
    const db = asUser(ALICE); const profile = doc(db, 'users/' + ALICE);
    await assertSucceeds(updateDoc(profile, {fullName: 'New name'}));
    await assertFails(updateDoc(profile, {timeZone: 'Europe/London'}));
    const b = writeBatch(db);
    b.update(profile, {timeZone: 'Europe/London'});
    b.update(ownRef(db, 'plannerState/current'), {inputRevision: 1});
    await assertSucceeds(b.commit());
  });
  for (const path of ['classes/c', 'availability/weekly', 'availabilityOverrides/2026-12-28']) {
    it('fences create, update and delete of ' + path, async () => {
      await seedAcademic(); const db = asUser(ALICE); const ref = ownRef(db, path);
      await assertFails(setDoc(ref, {fixture: true}));
      await assertSucceeds(mutate(db, path, {fixture: true}, 1, true));
      await assertFails(updateDoc(ref, {fixture: false}));
      await assertSucceeds(mutate(db, path, {fixture: false}, 2));
      await assertFails(deleteDoc(ref));
      const b = writeBatch(db);
      b.delete(ref); b.update(ownRef(db, 'plannerState/current'), {inputRevision: 3});
      await assertSucceeds(b.commit());
    });
  }
  it('supports default settings initialization, cosmetic edits, and fenced planning updates', async () => {
    await seedAcademic(); const db = asUser(ALICE); const ref = ownRef(db, 'settings/main');
    await assertSucceeds(setDoc(ref, {sessionMinutes: 50, breakMinutes: 10, dailyLimitMinutes: 240, theme: 'system'}));
    await assertSucceeds(updateDoc(ref, {theme: 'dark'}));
    await assertFails(updateDoc(ref, {breakMinutes: 5}));
    await assertFails(mutate(db, 'settings/main', {breakMinutes: -1}));
    await assertSucceeds(mutate(db, 'settings/main', {breakMinutes: 5}));
    await assertFails(deleteDoc(ref));
  });
  it('requires an existing planner state before a session or planning mutation', async () => {
    const db = asUser(ALICE);
    const sessionRef = ownRef(db, 'studySessions/new');
    const stateRef = ownRef(db, 'plannerState/current');
    await assertFails(setDoc(sessionRef, sessionData()));
    const initializeAndAccept = writeBatch(db);
    initializeAndAccept.set(stateRef, acceptedState());
    initializeAndAccept.set(sessionRef, sessionData());
    await assertFails(initializeAndAccept.commit());
    await assertFails(setDoc(ownRef(db, 'classes/new'), {fixture: true}));
    assert.equal((await getDoc(sessionRef)).exists(), false);
    assert.equal((await getDoc(stateRef)).exists(), false);
    await assertSucceeds(setDoc(stateRef, initialState()));
  });
  it('accepts 60 sessions and atomically replaces them without touching pinned/history documents', async () => {
    await seedAcademic();
    const db = asUser(ALICE);
    const state = ownRef(db, 'plannerState/current');
    const horizonEnd = Timestamp.fromMillis(stamp.toMillis() + 7 * 86400000);
    const data = (i, revision) => {
      const start = stamp.toMillis() + Math.floor(i / 9) * 86400000 + (8 * 60 + (i % 9) * 30) * 60000;
      return sessionData({startAt: Timestamp.fromMillis(start),
        endAt: Timestamp.fromMillis(start + 20 * 60000), plannedMinutes: 20, planRevision: revision});
    };
    const first = writeBatch(db);
    for (let i = 0; i < 60; i++) first.set(ownRef(db, 'studySessions/old' + i), data(i, 1));
    first.update(state, {...acceptedState(), horizonEnd});
    await assertSucceeds(first.commit());
    const pinned = ownRef(db, 'studySessions/old0');
    const history = ownRef(db, 'studySessions/old1');
    await assertSucceeds(mutate(db, 'studySessions/old0', {isPinned: true}, 1));
    await assertFails(mutate(db, 'studySessions/old1', {status: 'completed'}, 2));
    await assertFails(mutate(db, 'tasks/t1', {remainingMinutes: 40}, 2));
    await assertSucceeds(completeWithLog(db, 'old1', 2));
    const pinnedBefore = (await getDoc(pinned)).data();
    const historyBefore = (await getDoc(history)).data();
    const replacement = (invalid) => {
      const b = writeBatch(db);
      for (let i = 2; i < 60; i++) {
        b.delete(ownRef(db, 'studySessions/old' + i));
        b.set(ownRef(db, 'studySessions/new' + i), data(i, invalid && i === 59 ? 1 : 2));
      }
      b.update(pinned, {planRevision: 2, updatedAt: later});
      b.update(state, {...acceptedState(2, 2), horizonEnd});
      return b.commit();
    };
    await assertFails(replacement(true));
    assert.equal((await getDoc(state)).data().planRevision, 1);
    assert.equal((await getDocs(collection(db, `users/${ALICE}/studySessions`))).size, 60);
    assert.deepEqual((await getDoc(pinned)).data(), pinnedBefore);
    await assertSucceeds(replacement(false));
    const all = await getDocs(collection(db, `users/${ALICE}/studySessions`));
    assert.equal(all.size, 60);
    assert.equal(all.docs.filter(d => d.id.startsWith('new')).length, 58);
    assert.equal((await getDoc(state)).data().planRevision, 2);
    assert.equal((await getDoc(state)).data().inputRevision, 2);
    assert.deepEqual((await getDoc(pinned)).data(), {...pinnedBefore, planRevision: 2, updatedAt: later});
    assert.deepEqual((await getDoc(history)).data(), historyBefore);
  });
  it('accepts a multi-session plan, moves and unpins atomically, and protects completed history', async () => {
    await seedAcademic(); const db = asUser(ALICE); const ref = ownRef(db, 'studySessions/s0');
    await assertFails(setDoc(ref, sessionData()));
    const b = writeBatch(db);
    for (let i = 0; i < 30; i++) b.set(ownRef(db, 'studySessions/s' + i), sessionData());
    b.update(ownRef(db, 'plannerState/current'), acceptedState());
    await assertSucceeds(b.commit());
    await assertFails(updateDoc(ref, {isPinned: true}));
    await assertSucceeds(mutate(db, 'studySessions/s0', {isPinned: true}, 1));
    await assertFails(updateDoc(ref, {isPinned: false}));
    await assertSucceeds(mutate(db, 'studySessions/s0', {isPinned: false}, 2));
    await assertFails(mutate(db, 'studySessions/s0', {status: 'completed'}, 3));
    await assertSucceeds(completeWithLog(db, 's0', 3));
    await assertFails(mutate(db, 'studySessions/s0', {status: 'planned'}, 4));
    const remove = writeBatch(db);
    remove.delete(ref);
    remove.update(ownRef(db, 'plannerState/current'), acceptedState(2, 3));
    await assertFails(remove.commit());
    const replace = writeBatch(db);
    replace.delete(ownRef(db, 'studySessions/s1'));
    replace.update(ownRef(db, 'plannerState/current'), acceptedState(2, 3));
    await assertSucceeds(replace.commit());
  });
});


describe('SFP-39 PR B completed study history', () => {
  it('permits a log of a completed archived task without changing its status or completion', async () => {
    await seedAcademic(taskData({status: 'completed', completedAt: stamp, remainingMinutes: 0}),
      courseData({isArchived: true, archivedAt: stamp}));
    const db = asUser(ALICE); const b = writeBatch(db);
    const recordedAt = Timestamp.now();
    b.set(ownRef(db, 'studyLogs/log'), {taskId: 't1', courseId: 'c1', actualMinutes: 20,
      sessionId: null, studiedAt: recordedAt, method: 'manual', notes: null, createdAt: recordedAt});
    b.update(ownRef(db, 'tasks/t1'), {remainingMinutes: 0, updatedAt: later});
    b.update(ownRef(db, 'plannerState/current'), {inputRevision: 1, lastStudyLogId: 'log'});
    await assertSucceeds(b.commit());
  });
});
