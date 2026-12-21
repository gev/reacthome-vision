// _raw_db_worker.dart
import 'package:glue/either.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:vision/persistent/db.dart';
import 'package:vision/store/revision.dart';

class RawDbWorker {
  late final Database _db;
  late final PreparedStatement _lookup;
  late final PreparedStatement _selectAll;
  late final PreparedStatement _put;

  RawDbWorker({required String path}) {
    _db = sqlite3.open(path);
    try {
      _db.execute('PRAGMA busy_timeout = 5000');
      final mode = _db.select('PRAGMA journal_mode = WAL').single.values.first;
      if (mode != 'wal' && path != ':memory:') {
        throw StateError('Unable to enable SQLite WAL (mode: $mode)');
      }
      _db.execute('PRAGMA synchronous = FULL');
      _prepare();
    } catch (_) {
      _db.close();
      rethrow;
    }
  }

  void _prepare() {
    _db.execute('''
      CREATE TABLE IF NOT EXISTS data (
        key TEXT NOT NULL PRIMARY KEY,
        value TEXT NOT NULL,
        version INTEGER NOT NULL
      );
    ''');

    _lookup = _db.prepare('''
      SELECT key, value, version
      FROM data WHERE key = ?
    ''');

    _selectAll = _db.prepare('''
      SELECT key, value, version
      FROM data
    ''');

    _put = _db.prepare('''
      REPLACE INTO data (key, value, version)
      VALUES (?, ?, ?)
    ''');
  }

  // Синхронный lookup
  Either<DbError, Revision<String, int>> lookup(String key) {
    try {
      final res = _lookup.select([key]);
      if (res.isNotEmpty) {
        return Right(_toRecord(res.first));
      } else {
        return Left(DbError('$key not found'));
      }
    } catch (e) {
      return Left(DbError(e.toString()));
    }
  }

  Either<DbError, Map<String, Revision<String, int>>> selectAll() {
    try {
      final rows = _selectAll.select();
      return Right({
        for (final row in rows) row['key'] as String: _toRecord(row),
      });
    } catch (e) {
      return Left(DbError(e.toString()));
    }
  }

  // Синхронный store
  DbError? store(String key, Revision<String, int> value) {
    try {
      _put.execute([key, value.payload, value.version]);
      return null;
    } catch (e) {
      return DbError(e.toString());
    }
  }

  Revision<String, int> _toRecord(Row row) =>
      (payload: row['value'] as String, version: row['version'] as int);

  void dispose() {
    _lookup.close();
    _selectAll.close();
    _put.close();
    _db.close();
  }
}
