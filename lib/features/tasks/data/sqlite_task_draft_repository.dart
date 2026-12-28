import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/services/local_database.dart';
import '../domain/task_draft.dart';
import 'task_draft_failure.dart';
import 'task_draft_repository.dart';

const _table = 'task_drafts';
const _owned = 'uid = ? AND id = ?';

/// [TaskDraftRepository] on SQLite. Every statement names the [uid] it was
/// created for. Times are stored as UTC milliseconds.
final class SqliteTaskDraftRepository implements TaskDraftRepository {
  const SqliteTaskDraftRepository(this._database, {required this.uid});

  final LocalDatabase _database;
  final String uid;

  @override
  Future<List<TaskDraft>> list() => _run((db) async {
    final rows = await db.query(
      _table,
      where: 'uid = ?',
      whereArgs: [uid],
      orderBy: 'updatedAt DESC, id',
    );
    return List.unmodifiable(rows.map(_fromRow));
  });

  @override
  Future<void> add(TaskDraft draft) => _run(
    (db) => db.insert(_table, {
      'id': draft.id,
      'uid': uid,
      'title': draft.title,
      'notes': draft.notes,
      'createdAt': draft.createdAt.millisecondsSinceEpoch,
      'updatedAt': draft.updatedAt.millisecondsSinceEpoch,
    }),
  );

  @override
  Future<void> update(TaskDraft draft) => _run((db) async {
    final changed = await db.update(
      _table,
      {
        'title': draft.title,
        'notes': draft.notes,
        'updatedAt': draft.updatedAt.millisecondsSinceEpoch,
      },
      where: _owned,
      whereArgs: [uid, draft.id],
    );
    _requireFound(changed);
  });

  @override
  Future<void> delete(String draftId) => _run((db) async {
    _requireFound(
      await db.delete(_table, where: _owned, whereArgs: [uid, draftId]),
    );
  });

  void _requireFound(int rows) {
    if (rows == 0) throw const TaskDraftFailure(TaskDraftError.notFound);
  }

  /// Opens the database and turns its errors into safe ones.
  Future<T> _run<T>(Future<T> Function(Database db) action) async {
    try {
      return await action(await _database.open());
    } on TaskDraftFailure {
      rethrow;
    } catch (error) {
      // Only the type: a database error quotes the student's text.
      debugPrint('StudyFlow: draft storage failed (${error.runtimeType}).');
      throw const TaskDraftFailure(TaskDraftError.storage);
    }
  }

  static TaskDraft _fromRow(Map<String, Object?> row) => TaskDraft(
    id: row['id']! as String,
    title: row['title']! as String,
    notes: row['notes'] as String?,
    createdAt: _time(row['createdAt']),
    updatedAt: _time(row['updatedAt']),
  );

  static DateTime _time(Object? value) =>
      DateTime.fromMillisecondsSinceEpoch(value! as int, isUtc: true);
}
