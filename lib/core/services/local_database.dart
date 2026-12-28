import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

/// The app's SQLite file on this phone (SFP-62, D-058).
///
/// It holds only what is deliberately local: the task drafts. Everything else
/// stays in Firestore. Only repositories use it, never widgets.
class LocalDatabase {
  LocalDatabase({DatabaseFactory? factory, this.path = fileName})
    : _factory = factory ?? databaseFactory;

  /// Kept out of Android's backups by name (`res/xml/backup_rules.xml` and
  /// `data_extraction_rules.xml`).
  static const fileName = 'studyflow_local.db';

  /// Raise it with every schema change, and add an `onUpgrade` step that keeps
  /// the stored drafts.
  static const schemaVersion = 1;

  final DatabaseFactory _factory;

  /// Relative paths are inside the app's private database folder.
  final String path;

  Future<Database>? _opening;

  /// The open connection: one for the whole app, opened on first use. A
  /// failure is not kept, so the next call tries again.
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

  Future<void> close() async {
    final opening = _opening;
    _opening = null;
    if (opening == null) return;
    final Database database;
    try {
      database = await opening;
    } catch (_) {
      return; // It never opened.
    }
    await database.close();
  }

  /// `uid` leads the key, so the drafts of one account are found by index and
  /// two accounts never share a row.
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

/// Not tied to an account: each repository limits itself to its own uid.
final localDatabaseProvider = Provider<LocalDatabase>((ref) {
  final database = LocalDatabase();
  ref.onDispose(database.close);
  return database;
});
