// SFP-62: the draft repository against a real SQLite database.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/features/tasks/data/sqlite_task_draft_repository.dart';
import 'package:studyflow/features/tasks/data/task_draft_failure.dart';
import 'package:studyflow/models/model_validation_exception.dart';

import 'task_draft_test_support.dart';

Matcher _failsWith(TaskDraftError code) => throwsA(
  isA<TaskDraftFailure>().having((failure) => failure.code, 'code', code),
);

void main() {
  group('TaskDraft', () {
    test('requires a title', () {
      for (final title in ['', '   ']) {
        expect(
          () => buildDraft(title: title),
          throwsA(isA<ModelValidationException>()),
        );
      }
    });

    test('trims its text and treats blank notes as none', () {
      final draft = buildDraft(title: '  Essay ', notes: '  ');
      expect(draft.title, 'Essay');
      expect(draft.notes, isNull);
    });
  });

  group('SqliteTaskDraftRepository', () {
    test('starts empty', () async {
      final drafts = SqliteTaskDraftRepository(memoryDatabase(), uid: 'a');
      expect(await drafts.list(), isEmpty);
    });

    test('adds a draft and reads every field back', () async {
      final drafts = SqliteTaskDraftRepository(memoryDatabase(), uid: 'a');
      final edited = draftTime.add(const Duration(minutes: 5));
      await drafts.add(buildDraft(updatedAt: edited));

      final stored = (await drafts.list()).single;
      expect(stored.id, 'draft-1');
      expect(stored.title, 'Essay outline');
      expect(stored.notes, 'Three sources');
      expect(stored.createdAt, draftTime);
      expect(stored.createdAt.isUtc, isTrue);
      expect(stored.updatedAt, edited);
      expect(stored.updatedAt.isUtc, isTrue);
    });

    test('keeps quotes, line breaks and other scripts as typed', () async {
      final drafts = SqliteTaskDraftRepository(memoryDatabase(), uid: 'a');
      const title = "Robert'); DROP TABLE task_drafts;--";
      const notes = 'سطر ١\n"two" 📚';
      await drafts.add(buildDraft(title: title, notes: notes));

      final stored = (await drafts.list()).single;
      expect(stored.title, title);
      expect(stored.notes, notes);
    });

    test('lists several drafts, the last edited first', () async {
      final drafts = SqliteTaskDraftRepository(memoryDatabase(), uid: 'a');
      await drafts.add(buildDraft(id: 'one'));
      await drafts.add(
        buildDraft(
          id: 'two',
          createdAt: draftTime.add(const Duration(minutes: 1)),
        ),
      );
      await drafts.add(
        buildDraft(
          id: 'three',
          createdAt: draftTime.add(const Duration(minutes: 2)),
        ),
      );
      expect(
        [for (final d in await drafts.list()) d.id],
        ['three', 'two', 'one'],
      );

      await drafts.update(
        buildDraft(
          id: 'one',
          updatedAt: draftTime.add(const Duration(hours: 1)),
        ),
      );
      expect((await drafts.list()).first.id, 'one');
    });

    test(
      'an update changes title, notes and updatedAt, not createdAt',
      () async {
        final drafts = SqliteTaskDraftRepository(memoryDatabase(), uid: 'a');
        await drafts.add(buildDraft());
        await drafts.add(buildDraft(id: 'other', title: 'Untouched'));
        final later = draftTime.add(const Duration(hours: 1));
        await drafts.update(
          buildDraft(title: 'New title', notes: null, createdAt: later),
        );

        final stored = await drafts.list();
        expect(stored.first.title, 'New title');
        expect(stored.first.notes, isNull);
        expect(stored.first.createdAt, draftTime);
        expect(stored.first.updatedAt, later);
        expect(stored.last.title, 'Untouched');
        expect(stored.last.updatedAt, draftTime);
      },
    );

    test('deletes only the given draft', () async {
      final drafts = SqliteTaskDraftRepository(memoryDatabase(), uid: 'a');
      await drafts.add(buildDraft());
      await drafts.add(buildDraft(id: 'other'));
      await drafts.delete('draft-1');
      expect((await drafts.list()).single.id, 'other');
    });

    test('reports a draft that is not there, and an id used twice', () async {
      final drafts = SqliteTaskDraftRepository(memoryDatabase(), uid: 'a');
      await expectLater(
        drafts.update(buildDraft()),
        _failsWith(TaskDraftError.notFound),
      );
      await expectLater(
        drafts.delete('draft-1'),
        _failsWith(TaskDraftError.notFound),
      );
      await drafts.add(buildDraft());
      await expectLater(
        drafts.add(buildDraft(title: 'Second')),
        _failsWith(TaskDraftError.storage),
      );
      expect((await drafts.list()).single.title, 'Essay outline');
    });

    test('drafts are still there after closing and opening again', () async {
      final path = await temporaryDatabasePath();
      final first = fileDatabase(path);
      final before = SqliteTaskDraftRepository(first, uid: 'a');
      await before.add(buildDraft());
      await before.add(buildDraft(id: 'gone'));
      await before.update(buildDraft(title: 'Edited'));
      await before.delete('gone');
      await first.close();

      final after = SqliteTaskDraftRepository(fileDatabase(path), uid: 'a');
      expect((await after.list()).single.title, 'Edited');
    });

    test('an unreadable file is an error, and a later try works', () async {
      final path = await temporaryDatabasePath();
      final file = File(path)..writeAsStringSync('not a database ' * 100);
      final drafts = SqliteTaskDraftRepository(fileDatabase(path), uid: 'a');
      await expectLater(drafts.list(), _failsWith(TaskDraftError.storage));

      file.deleteSync();
      expect(await drafts.list(), isEmpty);
    });
  });

  group('two accounts on one device', () {
    test('each sees only its own drafts', () async {
      final database = memoryDatabase();
      final a = SqliteTaskDraftRepository(database, uid: 'a');
      final b = SqliteTaskDraftRepository(database, uid: 'b');
      await a.add(buildDraft(title: 'Draft of A'));
      expect(await b.list(), isEmpty);

      // The same id does not collide or reveal the other draft.
      await b.add(buildDraft(title: 'Draft of B'));
      expect((await a.list()).single.title, 'Draft of A');
      expect((await b.list()).single.title, 'Draft of B');
    });

    test('one cannot change or delete the draft of the other', () async {
      final database = memoryDatabase();
      final a = SqliteTaskDraftRepository(database, uid: 'a');
      final b = SqliteTaskDraftRepository(database, uid: 'b');
      await a.add(buildDraft());

      await expectLater(
        b.update(buildDraft(title: 'Taken')),
        _failsWith(TaskDraftError.notFound),
      );
      await expectLater(
        b.delete('draft-1'),
        _failsWith(TaskDraftError.notFound),
      );
      expect((await a.list()).single.title, 'Essay outline');
    });
  });
}
