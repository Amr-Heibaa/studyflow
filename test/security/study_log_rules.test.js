// Study-log security rules — SFP-59 (D-053).
//
// Runs against the Firestore Emulator with the demo project "demo-studyflow"
// (local only, never production). Start with:  npm test
//
// A study log may only be created by its owner, together with the exact
// workload, session and planner-revision changes of the app's recording
// transaction (FirebaseStudyLogRepository.recordStudySession). Logs are never
// updated or deleted by a client. plannerState.lastStudyLogId binds each
// commit to exactly one new log.

import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, it } from 'node:test';
import assert from 'node:assert/strict';

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  Timestamp,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  collection,
  increment,
  runTransaction,
  setDoc,
  updateDoc,
  writeBatch,
} from 'firebase/firestore';

const RULES_PATH = new URL('../../firestore.rules', import.meta.url);

const ALICE = 'alice';
const BOB = 'bob';
const MINUTE = 60 * 1000;
const HOUR = 60 * MINUTE;

let testEnv;

const asUser = (uid) => testEnv.authenticatedContext(uid).firestore();
const signedOut = () => testEnv.unauthenticatedContext().firestore();
const at = (offsetMs = 0) => Timestamp.fromMillis(Date.now() + offsetMs);

async function seed(path, data) {
  await testEnv.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), path), data);
  });
}

async function read(path) {
  let data;
  await testEnv.withSecurityRulesDisabled(async (context) => {
    data = (await getDoc(doc(context.firestore(), path))).data();
  });
  return data;
}

/** A task document as the app stores it (AcademicTask.toMap). */
function task(overrides = {}) {
  const now = at(-HOUR);
  return {
    courseId: 'c1',
    title: 'Revise chapter 3',
    description: null,
    type: 'assignment',
    deadline: at(7 * 24 * HOUR),
    priority: 'medium',
    estimatedMinutes: 120,
    remainingMinutes: 60,
    status: 'pending',
    source: 'manual',
    createdAt: now,
    updatedAt: now,
    completedAt: null,
    deletedAt: null,
    ...overrides,
  };
}

/** A study session document as the planner stores it. */
function session(overrides = {}) {
  const startAt = overrides.startAt ?? at(-2 * HOUR);
  const endAt = overrides.endAt ?? Timestamp.fromMillis(startAt.toMillis() + 50 * MINUTE);
  return {
    taskId: 't1',
    courseId: 'c1',
    startAt, endAt,
    plannedMinutes: (endAt.toMillis() - startAt.toMillis()) / MINUTE,
    createdAt: at(-3 * HOUR),
    planRevision: 1,
    status: 'planned',
    isPinned: false,
    updatedAt: at(-3 * HOUR),
    ...overrides,
  };
}

/** plannerState/current as created at sign-up (no marker yet). */
function plannerState(overrides = {}) {
  const initial = overrides.planRevision === 0;
  return {
    planRevision: 1,
    inputRevision: 5,
    generatedFromInputRevision: 5,
    horizonStart: initial ? null : at(-24 * HOUR),
    horizonEnd: initial ? null : at(6 * 24 * HOUR),
    lastAcceptedAt: initial ? null : at(-24 * HOUR),
    ...overrides,
  };
}

/** A new study log as StudyLog.toMap writes it. */
function log(overrides = {}) {
  const now = at();
  return {
    taskId: 't1',
    courseId: 'c1',
    sessionId: null,
    studiedAt: now,
    actualMinutes: 20,
    method: 'manual',
    notes: null,
    createdAt: now,
    ...overrides,
  };
}

const userDoc = (db, uid, path) => doc(db, `users/${uid}/${path}`);

/**
 * Writes one log commit as a batch, as the app's transaction would, with
 * optional tampering for bypass tests.
 */
async function commitLog(db, logId, data, options = {}) {
  const uid = options.uid ?? ALICE;
  const batch = writeBatch(db);
  batch.set(userDoc(db, uid, `studyLogs/${logId}`), data);
  if (!options.skipTask) {
    const before = options.remainingBefore ?? 60;
    const remaining = options.remaining
      ?? Math.max(0, before - data.actualMinutes);
    batch.update(userDoc(db, uid, `tasks/${data.taskId}`), {
      remainingMinutes: remaining,
      updatedAt: at(),
      ...(options.extraTask ?? {}),
    });
  }
  if (data.sessionId != null && !options.skipSession) {
    batch.update(userDoc(db, uid, `studySessions/${data.sessionId}`), {
      status: options.sessionStatus ?? 'completed',
      updatedAt: at(),
      ...(options.extraSession ?? {}),
    });
  }
  if (!options.skipState) {
    batch.update(userDoc(db, uid, 'plannerState/current'), {
      inputRevision: options.revision ?? increment(1),
      lastStudyLogId: options.marker === undefined ? logId : options.marker,
      ...(options.extraState ?? {}),
    });
  }
  for (const extra of options.extraWrites ?? []) extra(batch);
  return batch.commit();
}

/**
 * The app's recording transaction (reads first, alreadyRecorded when the
 * log exists), against the rules under test. Like
 * FirebaseStudyLogRepository, a commit that the rules deny because a
 * concurrent save of the same log won is reported as alreadyRecorded.
 */
async function recordLikeApp(db, logId, data) {
  for (let attempt = 1; ; attempt++) {
    try {
      return await recordTransaction(db, logId, data);
    } catch (error) {
      if (error?.code !== 'permission-denied') throw error;
      if (await read(`users/${ALICE}/studyLogs/${logId}`) !== undefined) {
        return 'alreadyRecorded';
      }
      // Built on reads a concurrent commit changed: retry with fresh reads,
      // as FirebaseStudyLogRepository does (at most 3 attempts).
      if (attempt >= 3) throw error;
    }
  }
}

async function recordTransaction(db, logId, data) {
  return runTransaction(db, async (tx) => {
    const logRef = userDoc(db, ALICE, `studyLogs/${logId}`);
    if ((await tx.get(logRef)).exists()) return 'alreadyRecorded';
    const taskRef = userDoc(db, ALICE, `tasks/${data.taskId}`);
    const stateRef = userDoc(db, ALICE, 'plannerState/current');
    const taskSnap = await tx.get(taskRef);
    await tx.get(stateRef);
    const sessionRef = data.sessionId == null
      ? null
      : userDoc(db, ALICE, `studySessions/${data.sessionId}`);
    if (sessionRef) await tx.get(sessionRef);
    tx.set(logRef, data);
    tx.update(taskRef, {
      remainingMinutes: Math.max(
        0,
        taskSnap.data().remainingMinutes - data.actualMinutes,
      ),
      updatedAt: at(),
    });
    if (sessionRef) {
      tx.update(sessionRef, { status: 'completed', updatedAt: at() });
    }
    tx.update(stateRef, { inputRevision: increment(1), lastStudyLogId: logId });
    return 'recorded';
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
  for (const uid of [ALICE, BOB]) {
    await seed(`users/${uid}`, { fullName: `${uid} (emulator test data)` });
    await seed(`users/${uid}/plannerState/current`, plannerState());
    for (const id of ['c1', 'c2']) {
      const timestamp = at(-HOUR);
      await seed(`users/${uid}/courses/${id}`, {name: id, code: null, instructor: null,
        creditHours: null, difficulty: 'medium', color: '#635BDB', isArchived: false,
        archivedAt: null, createdAt: timestamp, updatedAt: timestamp});
    }
    await seed(`users/${uid}/tasks/t1`, task());
    await seed(`users/${uid}/tasks/t2`, task({ courseId: 'c2' }));
    await seed(`users/${uid}/studySessions/s1`, session());
  }
});

describe('valid study-log commits', () => {
  it('records a manual log with the workload, revision and marker', async () => {
    const db = asUser(ALICE);
    await assertSucceeds(commitLog(db, 'log1', log()));
    const state = await read(`users/${ALICE}/plannerState/current`);
    assert.equal(state.inputRevision, 6);
    assert.equal(state.lastStudyLogId, 'log1');
    assert.equal((await read(`users/${ALICE}/tasks/t1`)).remainingMinutes, 40);
  });

  it('records through the app transaction and then reports alreadyRecorded', async () => {
    const db = asUser(ALICE);
    assert.equal(await recordLikeApp(db, 'log1', log()), 'recorded');
    assert.equal(await recordLikeApp(db, 'log1', log()), 'alreadyRecorded');
    const state = await read(`users/${ALICE}/plannerState/current`);
    assert.equal(state.inputRevision, 6);
  });

  it('records a timer log', async () => {
    const now = at();
    await assertSucceeds(commitLog(asUser(ALICE), 'log1', log({
      method: 'timer',
      studiedAt: now,
      createdAt: now,
    })));
  });

  it('records a session log and completes the planned session', async () => {
    const db = asUser(ALICE);
    await assertSucceeds(
      commitLog(db, 'session_s1', log({ sessionId: 's1', method: 'timer' })),
    );
    assert.equal((await read(`users/${ALICE}/studySessions/s1`)).status, 'completed');
  });

  it('records a missed session (persisted as planned, end in the past)', async () => {
    await seed(`users/${ALICE}/studySessions/s1`, session({
      startAt: at(-26 * HOUR),
    }));
    await assertSucceeds(
      commitLog(asUser(ALICE), 'session_s1', log({ sessionId: 's1' })),
    );
  });

  it('keeps a completed task completed with zero remaining (D-040)', async () => {
    const done = at(-HOUR);
    await seed(`users/${ALICE}/tasks/t1`, task({
      status: 'completed',
      completedAt: done,
      remainingMinutes: 0,
    }));
    await assertSucceeds(
      commitLog(asUser(ALICE), 'log1', log(), { remainingBefore: 0 }),
    );
    const stored = await read(`users/${ALICE}/tasks/t1`);
    assert.equal(stored.status, 'completed');
    assert.equal(stored.remainingMinutes, 0);
    assert.ok(stored.completedAt.isEqual(done));
  });

  it('clamps the workload at zero when the log exceeds the remaining time', async () => {
    await assertSucceeds(commitLog(asUser(ALICE), 'log1', log({ actualMinutes: 90 })));
    assert.equal((await read(`users/${ALICE}/tasks/t1`)).remainingMinutes, 0);
  });

  it('accepts a legacy plannerState without the marker, and a later marker', async () => {
    const db = asUser(ALICE);
    await assertSucceeds(commitLog(db, 'log1', log()));
    await assertSucceeds(commitLog(db, 'log2', log(), { remainingBefore: 40 }));
    const state = await read(`users/${ALICE}/plannerState/current`);
    assert.equal(state.lastStudyLogId, 'log2');
    assert.equal(state.inputRevision, 7);
  });

  it('back-dates a manual log by up to six days', async () => {
    const created = at();
    const studied = Timestamp.fromMillis(created.toMillis() - 144 * HOUR + MINUTE);
    await assertSucceeds(commitLog(asUser(ALICE), 'log1', log({
      studiedAt: studied,
      createdAt: created,
    })));
  });

  it('accepts notes and a log for a different course task', async () => {
    await assertSucceeds(commitLog(asUser(ALICE), 'log1', log({
      taskId: 't2',
      courseId: 'c2',
      notes: 'Practice questions',
    })));
  });
});

describe('minute limits (manual 1–600, timer 1–1440)', () => {
  const cases = [
    ['manual', 0, false],
    ['manual', 1, true],
    ['manual', 600, true],
    ['manual', 601, false],
    ['timer', 0, false],
    ['timer', 1, true],
    ['timer', 1440, true],
    ['timer', 1441, false],
  ];
  for (const [method, minutes, ok] of cases) {
    it(`${ok ? 'accepts' : 'rejects'} ${method} ${minutes} min`, async () => {
      const now = at();
      const commit = commitLog(asUser(ALICE), 'log1', log({
        method,
        actualMinutes: minutes,
        studiedAt: now,
        createdAt: now,
      }), { remainingBefore: 60 });
      await (ok ? assertSucceeds(commit) : assertFails(commit));
    });
  }

  it('rejects negative and fractional minutes', async () => {
    for (const minutes of [-30, 20.5]) {
      await assertFails(commitLog(asUser(ALICE), 'log1', log({ actualMinutes: minutes })));
    }
  });
});

describe('field and type validation', () => {
  it('rejects a missing field', async () => {
    const data = log();
    delete data.notes;
    await assertFails(commitLog(asUser(ALICE), 'log1', data));
  });

  it('rejects an extra field', async () => {
    await assertFails(commitLog(asUser(ALICE), 'log1', log({ verified: true })));
  });

  it('rejects wrong types and unknown methods', async () => {
    const db = asUser(ALICE);
    for (const bad of [
      { actualMinutes: '20' },
      { method: 'pomodoro' },
      { studiedAt: '2026-12-27T10:00:00Z' },
      { createdAt: Date.now() },
      { notes: 42 },
      { sessionId: 7 },
    ]) {
      await assertFails(commitLog(db, 'log1', log(bad)));
    }
  });

  it('rejects empty or blank text fields', async () => {
    const db = asUser(ALICE);
    for (const bad of [{ notes: '' }, { notes: '   ' }, { courseId: '' }]) {
      await assertFails(commitLog(db, 'log1', log(bad)));
    }
  });
});

describe('timestamps (±5 min of request.time)', () => {
  it('rejects createdAt more than five minutes in the future or past', async () => {
    const db = asUser(ALICE);
    for (const offset of [6 * MINUTE, -6 * MINUTE]) {
      const t = at(offset);
      await assertFails(commitLog(db, 'log1', log({ studiedAt: t, createdAt: t })));
    }
  });

  it('accepts a client clock up to a few minutes off', async () => {
    const t = at(3 * MINUTE);
    await assertSucceeds(commitLog(asUser(ALICE), 'log1', log({ studiedAt: t, createdAt: t })));
  });

  it('rejects studiedAt after createdAt', async () => {
    const created = at();
    await assertFails(commitLog(asUser(ALICE), 'log1', log({
      studiedAt: Timestamp.fromMillis(created.toMillis() + 1000),
      createdAt: created,
    })));
  });

  it('rejects manual back-dating beyond six days', async () => {
    const created = at();
    await assertFails(commitLog(asUser(ALICE), 'log1', log({
      studiedAt: Timestamp.fromMillis(created.toMillis() - 144 * HOUR - MINUTE),
      createdAt: created,
    })));
  });

  it('rejects a back-dated timer log', async () => {
    const created = at();
    await assertFails(commitLog(asUser(ALICE), 'log1', log({
      method: 'timer',
      studiedAt: Timestamp.fromMillis(created.toMillis() - HOUR),
      createdAt: created,
    })));
  });
});

describe('log IDs', () => {
  it('rejects a session log whose ID is not session_<sessionId>', async () => {
    await assertFails(commitLog(asUser(ALICE), 'random-id', log({ sessionId: 's1' })));
  });

  it('rejects a standalone log that uses the session_ prefix', async () => {
    await assertFails(commitLog(asUser(ALICE), 'session_s1', log()));
  });
});

describe('transaction binding (bypass attempts)', () => {
  it('rejects a standalone log create', async () => {
    await assertFails(setDoc(
      userDoc(asUser(ALICE), ALICE, 'studyLogs/log1'),
      log(),
    ));
  });

  it('rejects a commit without the task decrement', async () => {
    await assertFails(commitLog(asUser(ALICE), 'log1', log(), { skipTask: true }));
  });

  it('rejects a wrong decrement', async () => {
    const db = asUser(ALICE);
    for (const remaining of [60, 50, 39, 0]) {
      await assertFails(commitLog(db, 'log1', log(), { remaining }));
    }
  });

  it('rejects a commit without the revision increment or with +2', async () => {
    const db = asUser(ALICE);
    await assertFails(commitLog(db, 'log1', log(), { revision: 5 }));
    await assertFails(commitLog(db, 'log1', log(), { revision: 7 }));
  });

  it('rejects a commit without plannerState', async () => {
    await assertFails(commitLog(asUser(ALICE), 'log1', log(), { skipState: true }));
  });

  it('rejects a log for a missing or deleted task', async () => {
    const db = asUser(ALICE);
    await assertFails(commitLog(db, 'log1', log({ taskId: 'missing' }), { skipTask: true }));
    await seed(`users/${ALICE}/tasks/t1`, task({ deletedAt: at(-HOUR) }));
    await assertFails(commitLog(db, 'log1', log()));
  });

  it('rejects a log whose course does not match its task', async () => {
    await assertFails(commitLog(asUser(ALICE), 'log1', log({ courseId: 'c2' })));
  });

  it('rejects changing unrelated task fields in the same commit', async () => {
    const db = asUser(ALICE);
    for (const extra of [
      { status: 'completed' },
      { completedAt: at() },
      { courseId: 'c2' },
      { estimatedMinutes: 999 },
    ]) {
      await assertFails(commitLog(db, 'log1', log(), { extraTask: extra }));
    }
  });

  it('rejects changing unrelated plannerState fields in the same commit', async () => {
    const db = asUser(ALICE);
    for (const extra of [{ planRevision: 9 }, { generatedFromInputRevision: 6 }]) {
      await assertFails(commitLog(db, 'log1', log(), { extraState: extra }));
    }
  });

  it('rejects a missing or mismatched marker', async () => {
    const db = asUser(ALICE);
    await assertFails(commitLog(db, 'log1', log(), { marker: null }));
    await assertFails(commitLog(db, 'log1', log(), { marker: 'log2' }));
  });

  it('rejects a log ID under another account path', async () => {
    // Alice writes into Bob's account: denied by ownership on every document.
    await assertFails(commitLog(asUser(ALICE), 'log1', log(), { uid: BOB }));
  });

  it('applies all-or-nothing: a rejected commit writes nothing', async () => {
    await assertFails(commitLog(asUser(ALICE), 'log1', log(), { revision: 7 }));
    assert.equal(await read(`users/${ALICE}/studyLogs/log1`), undefined);
    assert.equal((await read(`users/${ALICE}/tasks/t1`)).remainingMinutes, 60);
    assert.equal((await read(`users/${ALICE}/plannerState/current`)).inputRevision, 5);
  });
});

describe('several logs in one commit', () => {
  function secondLog(batch, db, logId, data) {
    batch.set(userDoc(db, ALICE, `studyLogs/${logId}`), data);
  }

  it('rejects two equal-minute logs sharing one decrement and revision', async () => {
    const db = asUser(ALICE);
    await assertFails(commitLog(db, 'log1', log(), {
      extraWrites: [(batch) => secondLog(batch, db, 'log2', log())],
    }));
  });

  it('rejects two logs on different tasks sharing one revision', async () => {
    const db = asUser(ALICE);
    await assertFails(commitLog(db, 'log1', log(), {
      extraWrites: [(batch) => {
        secondLog(batch, db, 'log2', log({ taskId: 't2', courseId: 'c2' }));
        batch.update(userDoc(db, ALICE, 'tasks/t2'), {
          remainingMinutes: 40,
          updatedAt: at(),
        });
      }],
    }));
  });

  it('rejects two logs on a completed task with zero remaining', async () => {
    await seed(`users/${ALICE}/tasks/t1`, task({
      status: 'completed',
      completedAt: at(-HOUR),
      remainingMinutes: 0,
    }));
    const db = asUser(ALICE);
    await assertFails(commitLog(db, 'log1', log(), {
      remainingBefore: 0,
      extraWrites: [(batch) => secondLog(batch, db, 'log2', log())],
    }));
  });
});

describe('plannerState marker', () => {
  it('rejects a standalone marker update', async () => {
    await assertFails(updateDoc(
      userDoc(asUser(ALICE), ALICE, 'plannerState/current'),
      { lastStudyLogId: 'log1' },
    ));
  });

  it('rejects pointing the marker at an existing log', async () => {
    const db = asUser(ALICE);
    await assertSucceeds(commitLog(db, 'log1', log()));
    await assertSucceeds(commitLog(db, 'log2', log(), { remainingBefore: 40 }));
    await assertFails(updateDoc(
      userDoc(db, ALICE, 'plannerState/current'),
      { lastStudyLogId: 'log1', inputRevision: increment(1) },
    ));
  });

  it('rejects removing or clearing the marker', async () => {
    const db = asUser(ALICE);
    await assertSucceeds(commitLog(db, 'log1', log()));
    await assertFails(updateDoc(
      userDoc(db, ALICE, 'plannerState/current'),
      { lastStudyLogId: null },
    ));
  });

  it('rejects creating plannerState with a marker', async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await deleteDoc(doc(context.firestore(), `users/${ALICE}/plannerState/current`));
    });
    await assertFails(setDoc(
      userDoc(asUser(ALICE), ALICE, 'plannerState/current'),
      plannerState({ lastStudyLogId: 'log1' }),
    ));
  });

  it('keeps planner revisions unrelated to study logging working', async () => {
    const db = asUser(ALICE);
    const state = userDoc(db, ALICE, 'plannerState/current');
    await assertSucceeds(updateDoc(state, { inputRevision: increment(1) }));
    await assertSucceeds(commitLog(db, 'log1', log()));
    await assertSucceeds(updateDoc(state, {
      planRevision: increment(1),
      generatedFromInputRevision: 7,
      lastAcceptedAt: at(),
    }));
    assert.equal((await read(`users/${ALICE}/plannerState/current`)).lastStudyLogId, 'log1');
  });

  it('keeps account setup (plannerState without a marker) working', async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await deleteDoc(doc(context.firestore(), `users/${ALICE}/plannerState/current`));
    });
    await assertSucceeds(setDoc(
      userDoc(asUser(ALICE), ALICE, 'plannerState/current'),
      plannerState({ inputRevision: 0, planRevision: 0, generatedFromInputRevision: 0 }),
    ));
  });
});

describe('session eligibility', () => {
  it('rejects a log for a cancelled or completed session', async () => {
    for (const status of ['cancelled', 'completed']) {
      await seed(`users/${ALICE}/studySessions/s1`, session({ status }));
      await assertFails(commitLog(asUser(ALICE), 'session_s1', log({ sessionId: 's1' }), {
        sessionStatus: status,
      }));
    }
  });

  it('rejects a session of another task', async () => {
    await seed(`users/${ALICE}/studySessions/s1`, session({ taskId: 't2', courseId: 'c2' }));
    await assertFails(commitLog(asUser(ALICE), 'session_s1', log({ sessionId: 's1' })));
  });

  it('logs a session whose task moved course to the task\'s current course (D-056)', async () => {
    const db = asUser(ALICE);
    // The task now belongs to c2; the session still records c1.
    await seed(`users/${ALICE}/tasks/t1`, task({ courseId: 'c2' }));
    await assertFails(commitLog(db, 'session_s1', log({ sessionId: 's1' })));
    await assertSucceeds(
      commitLog(db, 'session_s1', log({ sessionId: 's1', courseId: 'c2' })),
    );
    assert.equal((await read(`users/${ALICE}/studySessions/s1`)).courseId, 'c1');
  });

  it('rejects a missing session', async () => {
    await assertFails(commitLog(asUser(ALICE), 'session_none', log({ sessionId: 'none' }), {
      skipSession: true,
    }));
  });

  it('rejects a session log that does not complete the session', async () => {
    const db = asUser(ALICE);
    await assertFails(commitLog(db, 'session_s1', log({ sessionId: 's1' }), { skipSession: true }));
    await assertFails(commitLog(db, 'session_s1', log({ sessionId: 's1' }), {
      sessionStatus: 'cancelled',
    }));
  });

  it('rejects changing other session fields in the same commit', async () => {
    const db = asUser(ALICE);
    for (const extra of [{ plannedMinutes: 500 }, { taskId: 't2' }, { isPinned: true }]) {
      await assertFails(commitLog(db, 'session_s1', log({ sessionId: 's1' }), {
        extraSession: extra,
      }));
    }
  });

  it('rejects a second log after the session was completed', async () => {
    const db = asUser(ALICE);
    await assertSucceeds(commitLog(db, 'session_s1', log({ sessionId: 's1' })));
    // Reopening the session does not allow another log: the ID already exists.
    await seed(`users/${ALICE}/studySessions/s1`, session());
    await assertFails(commitLog(db, 'session_s1', log({ sessionId: 's1' }), {
      remainingBefore: 40,
    }));
    assert.equal(
      await recordLikeApp(db, 'session_s1', log({ sessionId: 's1' })),
      'alreadyRecorded',
    );
  });
});

describe('immutability and isolation', () => {
  it('denies updating or deleting a log, even for the owner', async () => {
    const db = asUser(ALICE);
    await assertSucceeds(commitLog(db, 'log1', log()));
    const ref = userDoc(db, ALICE, 'studyLogs/log1');
    await assertFails(updateDoc(ref, { actualMinutes: 1 }));
    await assertFails(setDoc(ref, log({ actualMinutes: 1 })));
    await assertFails(deleteDoc(ref));
  });

  it('lets the owner read and list their logs', async () => {
    const db = asUser(ALICE);
    await assertSucceeds(commitLog(db, 'log1', log()));
    await assertSucceeds(getDoc(userDoc(db, ALICE, 'studyLogs/log1')));
    await assertSucceeds(getDocs(collection(db, `users/${ALICE}/studyLogs`)));
  });

  it('denies other students and signed-out clients', async () => {
    await seed(`users/${BOB}/studyLogs/b1`, log());
    for (const db of [asUser(ALICE), signedOut()]) {
      await assertFails(getDoc(userDoc(db, BOB, 'studyLogs/b1')));
      await assertFails(getDocs(collection(db, `users/${BOB}/studyLogs`)));
      await assertFails(deleteDoc(userDoc(db, BOB, 'studyLogs/b1')));
    }
    await assertFails(commitLog(signedOut(), 'log1', log()));
  });
});

describe('concurrency', () => {
  it('records concurrent distinct logs once each (60 − 20 − 15 = 25, +2)', async () => {
    const db = asUser(ALICE);
    const results = await Promise.all([
      recordLikeApp(db, 'log1', log({ actualMinutes: 20 })),
      recordLikeApp(asUser(ALICE), 'log2', log({ actualMinutes: 15 })),
    ]);
    assert.deepEqual(results.sort(), ['recorded', 'recorded']);
    assert.equal((await read(`users/${ALICE}/tasks/t1`)).remainingMinutes, 25);
    assert.equal((await read(`users/${ALICE}/plannerState/current`)).inputRevision, 7);
  });

  it('records concurrent saves of the same session once', async () => {
    const data = log({ sessionId: 's1' });
    const results = await Promise.all([
      recordLikeApp(asUser(ALICE), 'session_s1', data),
      recordLikeApp(asUser(ALICE), 'session_s1', data),
    ]);
    assert.deepEqual(results.sort(), ['alreadyRecorded', 'recorded']);
    assert.equal((await read(`users/${ALICE}/plannerState/current`)).inputRevision, 6);
  });

  it('keeps a concurrent task edit and a log consistent', async () => {
    const db = asUser(ALICE);
    const editor = asUser(ALICE);
    await Promise.all([
      recordLikeApp(db, 'log1', log({ actualMinutes: 20 })),
      runTransaction(editor, async (tx) => {
        const ref = userDoc(editor, ALICE, 'tasks/t1');
        await tx.get(ref);
        const state = userDoc(editor, ALICE, 'plannerState/current');
        await tx.get(state);
        tx.update(ref, { title: 'Renamed', updatedAt: at() });
        tx.update(state, { inputRevision: increment(1) });
      }),
    ]);
    const stored = await read(`users/${ALICE}/tasks/t1`);
    assert.equal(stored.remainingMinutes, 40);
    assert.equal(stored.title, 'Renamed');
    const state = await read(`users/${ALICE}/plannerState/current`);
    assert.equal(state.inputRevision, 7);
    assert.equal(state.lastStudyLogId, 'log1');
  });
});
