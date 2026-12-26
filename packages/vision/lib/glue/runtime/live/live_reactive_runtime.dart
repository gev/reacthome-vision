import 'dart:async';
import 'dart:typed_data';

import 'package:glue/either.dart';
import 'package:glue/env.dart';
import 'package:glue/ir.dart';
import 'package:glue/module.dart';
import 'package:glue/module/registry.dart';
import 'package:glue/runtime.dart';
import 'package:vision/glue/discovery_store.dart';
import 'package:vision/glue/pub_sub/glue_subscriber.dart';
import 'package:vision/glue/runtime/live/live_env.dart';
import 'package:vision/glue/runtime/live/live_storage.dart';
import 'package:vision/glue/runtime/reactive_runtime.dart';
import 'package:vision/store/put.dart';
import 'package:vision/store/revision.dart';
import 'package:vision/store/version.dart';

class LiveReactiveRuntime extends ReactiveRuntime
    implements Version<String, int>, Put<String, Revision<Ir, int>> {
  final StreamController<Uint8List> _sink;
  final GlueSubscriber _subscriber;
  final LiveStorage _storage;

  final Map<String, int> _versions = {};

  late final Runtime _runtime;

  LiveReactiveRuntime({
    required Env base,
    required this._sink,
    required this._subscriber,
    required this._storage,
    required DiscoveryStore discoveryStore,
    required ModuleInfo connectivityModule,
    required super.log,
  }) {
    _runtime = Runtime.initial(
      makeLiveEnv(
        base: base,
        sink: _sink,
        subscriber: _subscriber,
        runtime: this,
        storage: _storage,
        discoveryStore: discoveryStore,
        connectivityModule: connectivityModule,
        log: log,
      ),
    );
  }

  @override
  Runtime get runtime => _runtime;

  @override
  int? version(String name) => _versions[name];

  @override
  void put(String name, Revision<Ir, int> value) {
    final module = registerDeclaration(value.payload, expectedName: name);
    if (module == null) return;

    _versions[name] = value.version;
    _storage.codeDb?.store(name, value).then((error) {
      if (error != null) log.error(error);
    });
    refreshModule(module);
  }

  @override
  Future<Iterable<ModuleExpr>> preloadModules() async {
    final db = _storage.codeDb;
    if (db == null) {
      return [];
    }

    switch (await db.selectAll()) {
      case Left(value: final error):
        log.error(error.message);
        return [];
      case Right(:final value):
        final modules = <ModuleExpr>[];
        for (final entry in value.entries) {
          if (_versions.containsKey(entry.key)) continue;
          _versions[entry.key] = entry.value.version;
          modules.add((name: entry.key, expr: entry.value.payload));
        }
        return modules;
    }
  }

  @override
  void loadModule(String name) {
    final db = _storage.codeDb;
    if (db != null && !isModuleRegistered(runtime.registry, name)) {
      db.lookup(name).then((value) {
        switch (value) {
          case Right(:final value):
            if (isModuleRegistered(runtime.registry, name)) return;
            final module = registerDeclaration(
              value.payload,
              expectedName: name,
            );
            if (module == null) return;
            _versions[name] = value.version;
            refreshModule(module);
          case Left(value: final error):
            log.error(error.message);
        }
      });
    }
  }
}
