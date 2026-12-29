import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

/// The SQLite database on the phone.
class LocalDatabase {
  LocalDatabase({DatabaseFactory? factory, this.path = fileName})
    : _factory = factory ?? databaseFactory;

  static const fileName = 'studyflow_local.db';

  static const schemaVersion = 1;

  final DatabaseFactory _factory;

  final String path;

  Future<Database>? _opening;

  /// Opens the database once and reuses it.
  Future<Database> open() async {
    final opening = _opening ??= _factory.openDatabase(
      path,
      options: OpenDatabaseOptions(version: schemaVersion, onCreate: _create),
    );
    try {
      return await opening;
    } catch (_) {
      if (identical(_opening, opening)) _opening = null;
      rethrow;
    }
  }

  /// Closes the database.
  Future<void> close() async {
    final opening = _opening;
    _opening = null;
    if (opening == null) return;
    final Database database;
    try {
      database = await opening;
    } catch (_) {
      return;
    }
    await database.close();
  }

  /// Creates the drafts table.
  static Future<void> _create(Database db, int version) => db.execute('''
CREATE TABLE task_drafts (
  id TEXT NOT NULL,
  uid TEXT NOT NULL,
  title TEXT NOT NULL CHECK (length(trim(title)) > 0),
  notes TEXT,
  createdAt INTEGER NOT NULL,
  updatedAt INTEGER NOT NULL,
  PRIMARY KEY (uid, id)
)''');
}

/// Gives the app its local database.
final localDatabaseProvider = Provider<LocalDatabase>((ref) {
  final database = LocalDatabase();
  ref.onDispose(database.close);
  return database;
});
