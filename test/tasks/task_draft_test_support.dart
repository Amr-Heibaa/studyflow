import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:studyflow/core/services/local_database.dart';
import 'package:studyflow/features/tasks/data/task_draft_failure.dart';
import 'package:studyflow/features/tasks/data/task_draft_repository.dart';
import 'package:studyflow/features/tasks/domain/task_draft.dart';

final draftTime = DateTime.utc(2026, 12, 28, 9);

TaskDraft buildDraft({
  String id = 'draft-1',
  String title = 'Essay outline',
  String? notes = 'Three sources',
  DateTime? createdAt,
  DateTime? updatedAt,
}) => TaskDraft(
  id: id,
  title: title,
  notes: notes,
  createdAt: createdAt ?? draftTime,
  updatedAt: updatedAt ?? createdAt ?? draftTime,
);

/// Real SQLite on the test machine, in memory. It runs without an isolate, so
/// widget tests can pump it.
LocalDatabase memoryDatabase() {
  final database = LocalDatabase(
    factory: databaseFactoryFfiNoIsolate,
    path: inMemoryDatabasePath,
  );
  addTearDown(database.close);
  return database;
}

/// A database file that a test can close and open again.
Future<String> temporaryDatabasePath() async {
  final folder = await Directory.systemTemp.createTemp('studyflow_drafts_');
  addTearDown(() => folder.delete(recursive: true));
  return '${folder.path}/drafts.db';
}

LocalDatabase fileDatabase(String path) {
  final database = LocalDatabase(
    factory: databaseFactoryFfiNoIsolate,
    path: path,
  );
  addTearDown(database.close);
  return database;
}

/// Drafts in memory. Reads and writes can wait or fail, on demand.
class FakeTaskDraftRepository implements TaskDraftRepository {
  final stored = <TaskDraft>[];
  Completer<List<TaskDraft>>? reads;
  bool failWrites = false;

  /// Holds every write until the test completes it.
  Completer<void>? writeGate;

  Future<void> _write() async {
    await writeGate?.future;
    if (failWrites) throw const TaskDraftFailure(TaskDraftError.storage);
  }

  @override
  Future<List<TaskDraft>> list() async => reads?.future ?? [...stored];

  @override
  Future<void> add(TaskDraft draft) async {
    await _write();
    stored.add(draft);
  }

  @override
  Future<void> update(TaskDraft draft) async {
    await _write();
    stored[stored.indexWhere((old) => old.id == draft.id)] = draft;
  }

  @override
  Future<void> delete(String draftId) async {
    await _write();
    stored.removeWhere((draft) => draft.id == draftId);
  }
}
