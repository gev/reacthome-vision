import 'dart:async';
import 'dart:io';

import 'package:glue/env.dart';
import 'package:glue/parse.dart';
import 'package:path/path.dart' as p;
import 'package:vision/glue/discovery_store.dart';
import 'package:vision/glue/runtime/local/dynamic/dynamic_local_reactive_runtime.dart';
import 'package:vision/glue/runtime/local/local_logger.dart';
import 'package:vision/glue/runtime/local/local_storage.dart';
import 'package:vision/util/logger.dart';
import 'package:watcher/watcher.dart';

class DynamicLocalOrchestrator {
  final String _codePath;
  final DiscoveryStore _discoveryStore;

  late final Logger log;
  late final DynamicLocalReactiveRuntime reactiveRuntime;
  late final LocalStorage _storage;

  late final StreamSubscription<WatchEvent> _subscription;

  DynamicLocalOrchestrator({
    required Env base,
    GlueParser? parser,
    required Directory path,
    required this._codePath,
    required this._discoveryStore,
  }) {
    log = LocalLogger();

    _storage = LocalStorage(path: path, log: log);

    reactiveRuntime = DynamicLocalReactiveRuntime(
      base: base,
      parser: parser,
      codePath: _codePath,
      storage: _storage,
      discoveryStore: _discoveryStore,
      log: log,
    );
    final watcher = DirectoryWatcher(_codePath);
    _subscription = watcher.events.listen(_watch);
  }

  void _watch(WatchEvent event) {
    if (event.type == .MODIFY) {
      final relativePath = p.relative(event.path, from: _codePath);
      final pathWithoutExt = p.withoutExtension(relativePath);
      final name = pathWithoutExt.replaceAll(p.separator, '.');
      reactiveRuntime.loadModuleFromFile(name: name, path: event.path);
    }
  }

  void dispose() {
    _subscription.cancel();
    reactiveRuntime.dispose();
    _storage.dispose();
  }
}
