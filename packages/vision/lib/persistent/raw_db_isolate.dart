import 'dart:isolate';

import 'db_command.dart';
import 'raw_db_worker.dart';

typedef RawDbIsolate = ({String path, SendPort port});

void rawDbIsolate(RawDbIsolate initData) {
  final db = RawDbWorker(path: initData.path);
  final port = ReceivePort();
  initData.port.send(port.sendPort);

  port.listen((message) {
    // Wrap replies because a null message is the isolate exit notification.
    switch (message as DbCommand) {
      case LookupCmd(:final key):
        initData.port.send((db.lookup(key),));
      case SelectAllCmd():
        initData.port.send((db.selectAll(),));
      case StoreCmd(:final key, :final value):
        initData.port.send((db.store(key, value),));
      case DisposeCmd():
        db.dispose();
        port.close();
        Isolate.exit();
    }
  });
}
