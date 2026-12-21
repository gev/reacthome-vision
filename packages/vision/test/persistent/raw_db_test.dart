import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:glue/either.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:vision/persistent/db.dart';
import 'package:vision/persistent/raw_db.dart';

void main() {
  late Directory dir;
  late String path;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('vision-db-');
    path = '${dir.path}/local.db';
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('shutdown drains all open stores including cached applets', () async {
    final paths = [path, '${dir.path}/remote.db', '${dir.path}/code.db'];
    final databases = [for (final file in paths) RawDb(path: file)];
    final writes = [
      for (final db in databases)
        db.store('key', (payload: 'saved', version: 1)),
    ];
    await RawDb.closeAll();
    expect(await Future.wait(writes), everyElement(isNull));
    for (final file in paths) {
      final reader = sqlite3.open(file, mode: OpenMode.readOnly);
      try {
        expect(
          reader.select('SELECT value FROM data').single['value'],
          'saved',
        );
        expect(reader.select('PRAGMA quick_check').single.values.first, 'ok');
      } finally {
        reader.close();
      }
    }
  });

  test(
    'migrates an existing rollback journal database and preserves rows',
    () async {
      final original = sqlite3.open(path);
      original.execute('PRAGMA journal_mode = DELETE');
      original.execute(
        'CREATE TABLE data (key TEXT PRIMARY KEY, value TEXT NOT NULL, version INTEGER NOT NULL)',
      );
      original.execute("INSERT INTO data VALUES ('old', 'saved', 1)");
      original.close();
      final db = RawDb(path: path);
      addTearDown(db.dispose);
      final old = await db.lookup('old');
      expect(old.match((e) => throw e, (v) => v.payload), 'saved');
      final observer = sqlite3.open(path);
      try {
        expect(
          observer.select('PRAGMA journal_mode').single.values.first,
          'wal',
        );
        expect(await db.store('new', (payload: 'next', version: 2)), isNull);
        expect(observer.select('SELECT * FROM data'), hasLength(2));
      } finally {
        observer.close();
      }
    },
  );

  test(
    'immediate dispose drains startup writes and rejects later requests',
    () async {
      final db = RawDb(path: path);
      final writes = [
        for (var i = 0; i < 50; i++)
          db.store('key', (payload: 'value$i', version: i)),
      ];
      final closing = db.dispose();
      expect(
        await db.store('key', (payload: 'late', version: 51)),
        isA<DbError>(),
      );
      await closing;
      await db.dispose();
      expect(await Future.wait(writes), everyElement(isNull));
      final reopened = RawDb(path: path);
      addTearDown(reopened.dispose);
      final rows = await reopened.selectAll();
      expect(rows.match((e) => throw e, (v) => v['key']), (
        payload: 'value49',
        version: 49,
      ));
    },
  );

  test('startup failure completes queued and subsequent requests', () async {
    final db = RawDb(path: '${dir.path}/missing/local.db');
    final read = db.lookup('key');
    final write = db.store('key', (payload: 'test', version: 1));
    expect(await read, isA<Left>());
    expect(await write, isA<DbError>());
    expect(await db.selectAll(), isA<Left>());
    await db.dispose();
  });
}
