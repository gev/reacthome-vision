import 'dart:async';
import 'dart:collection';
import 'dart:isolate';

import 'package:glue/either.dart';
import 'package:vision/persistent/db.dart';
import 'package:vision/persistent/db_command.dart';
import 'package:vision/persistent/raw_db_isolate.dart';
import 'package:vision/store/revision.dart';

class RawDb implements Db<String, String, int> {
  static final _open = <RawDb>{};

  /// Drain all stores owned by this isolate, including cached applets.
  static Future<void> closeAll() async {
    await Future.wait(_open.map((db) => db.dispose()));
  }

  final _events = ReceivePort();
  final _exited = Completer<void>();
  final _startup = <DbCommand>[];
  // The worker processes commands synchronously and replies in FIFO order.
  final _pending = Queue<Completer<Object?>>();
  SendPort? _worker;
  DbError? _unavailable;

  RawDb({required String path}) {
    _open.add(this);
    _events.listen(_onEvent);
    _spawn(path);
  }

  Future<void> _spawn(String path) async {
    final port = _events.sendPort;
    try {
      await Isolate.spawn(
        rawDbIsolate,
        (path: path, port: port),
        onError: port,
        onExit: port,
      );
    } catch (error) {
      _finish(DbError(error.toString()));
    }
  }

  void _onEvent(dynamic event) {
    switch (event) {
      case SendPort port:
        _worker = port;
        _startup.forEach(port.send);
        _startup.clear();
      case (Object? result,):
        _pending.removeFirst().complete(result);
      case List error:
        _unavailable = DbError(error.first.toString());
      case null:
        _finish(_unavailable ?? const DbError('Database worker exited'));
    }
  }

  void _finish(DbError error) {
    _open.remove(this);
    _unavailable = error;
    _events.close();
    _startup.clear();
    while (_pending.isNotEmpty) {
      _pending.removeFirst().complete(error);
    }
    _exited.complete();
  }

  void _send(DbCommand command) {
    final worker = _worker;
    if (worker == null) {
      _startup.add(command);
    } else {
      worker.send(command);
    }
  }

  Future<Object?> _request(DbCommand command) {
    final error = _unavailable;
    if (error != null) return Future.value(error);
    final reply = Completer<Object?>();
    _pending.add(reply);
    _send(command);
    return reply.future;
  }

  Future<Either<DbError, T>> _read<T>(DbCommand command) async {
    final result = await _request(command);
    if (result is DbError) return Left(result);
    return result as Either<DbError, T>;
  }

  @override
  Future<Either<DbError, Revision<String, int>>> lookup(String key) =>
      _read(LookupCmd(key));

  @override
  Future<Either<DbError, Map<String, Revision<String, int>>>> selectAll() =>
      _read(SelectAllCmd());

  @override
  Future<DbError?> store(String key, Revision<String, int> value) async =>
      await _request(StoreCmd(key, value)) as DbError?;

  Future<void> dispose() {
    if (_unavailable == null) {
      _unavailable = const DbError('Database closed');
      _send(DisposeCmd());
    }
    return _exited.future;
  }
}
