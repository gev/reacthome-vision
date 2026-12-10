import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glue/compile.dart';
import 'package:glue/env.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue/module.dart';
import 'package:glue/module/import.dart';
import 'package:glue/module/registration.dart';
import 'package:glue/parse.dart';
import 'package:glue/runtime.dart';
import 'package:vision/glue/discovery_store.dart';
import 'package:vision/glue/pub_sub/glue_subscriber.dart';
import 'package:vision/glue/runtime/live/live_env.dart';
import 'package:vision/glue/runtime/live/live_reactive_runtime.dart';
import 'package:vision/glue/runtime/live/live_storage.dart';
import 'package:vision/glue/runtime/local/local_env.dart';
import 'package:vision/glue/runtime/local/local_reactive_runtime.dart';
import 'package:vision/glue/runtime/local/local_storage.dart';
import 'package:vision/glue/stores/local_persistent_store.dart';
import 'package:vision/glue/stores/remote_persistent_store.dart';
import 'package:vision/glue/stores/remote_store.dart';
import 'package:vision/persistent/assets.dart';
import 'package:vision/util/logger.dart';

class _LocalRuntime extends Fake implements LocalReactiveRuntime {
  @override
  void loadModule(String name) {} // Test modules are preloaded into the registry.
}

class _LocalStore extends Fake implements LocalPersistentStore {
  @override
  ValueNotifier<Ir> lookup(String key, Ir defaultValue) =>
      ValueNotifier(defaultValue);
}

class _LocalStorage extends Fake implements LocalStorage {
  @override
  final LocalPersistentStore localPersistentStore = _LocalStore();
}

class _RemoteStore extends Fake implements RemoteStore {}

class _RemotePersistentStore extends Fake implements RemotePersistentStore {}

class _Assets extends Fake implements Assets {}

class _LiveStorage extends Fake implements LiveStorage {
  @override
  final LocalPersistentStore localPersistentStore = _LocalStore();
  @override
  final RemoteStore remoteStore = _RemoteStore();
  @override
  final RemotePersistentStore remotePersistentStore = _RemotePersistentStore();
  @override
  final Assets assets = _Assets();
}

class _LiveRuntime extends Fake implements LiveReactiveRuntime {}

class _Subscriber extends Fake implements GlueSubscriber {}

class _Log extends Logger {
  @override
  void log<M>(M message, {required String tag}) {}
}

Ir parse(String source) => parseGlue(source).match((e) => fail('$e'), compile);

Iterable<IrList> calls(Ir expression, String name) sync* {
  if (expression is IrList) {
    if (expression.elements.isNotEmpty &&
        expression.elements.first == IrSymbol(name)) {
      yield expression;
    }
    for (final child in expression.elements) {
      yield* calls(child, name);
    }
  } else if (expression is IrObject) {
    for (final child in expression.properties.values) {
      yield* calls(child, name);
    }
  }
}

RegisteredModule load(String path) =>
    parseModule(parse(File(path).readAsStringSync()))
        .match((e) => fail(e), (module) => module);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final log = _Log();
  late DiscoveryStore discovery;
  setUp(() {
    discovery = DiscoveryStore();
  });
  tearDown(() {
    discovery.dispose();
  });
  for (final app in ['flow', 'lab']) {
    test('imports the $app entry point', () {
      final env = makeLocalEnv(
        runtime: _LocalRuntime(),
        storage: _LocalStorage(),
        discoveryStore: discovery,
        log: log,
      );
      final modules = Directory('../apps/$app/glue')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.glue'))
          .map((f) => load(f.path));
      final registry = {for (final module in modules) module.name: module};
      final runtime = Runtime.initial(env).copyWith(registry: registry);
      final main = runEval(
        importModule('main').bind((_) => eval(IrSymbol('main'))),
        runtime,
      ).match((e) => fail('$e'), (v) => v.$1);
      expect(main, isA<IrClosure>());
    });
  }
  for (final path in ['screen/edit-home', 'widget/discovery']) {
    test('local $path preserves home fields and replaces the name', () {
      final storage = _LocalStorage();
      var env = makeLocalEnv(
        runtime: _LocalRuntime(),
        storage: storage,
        discoveryStore: discovery,
        log: log,
      );
      env = defineVar(
        'home',
        IrObject({'name': IrString('old'), 'id': IrInteger(7)}),
        env,
      );
      env = defineVar('name', IrString('new'), env);
      final module = load('../apps/flow/glue/$path.glue');
      final merge = module.body.expand((form) => calls(form, 'merge')).single;
      final value = runEvalSimple(
        eval(merge),
        env,
      ).match((e) => fail('$e'), (v) => v.$1);
      expect(value, IrObject({'name': IrString('new'), 'id': IrInteger(7)}));
    });
  }
  test('live screen accepts proxy payload and merges the project ID', () {
    final subscriber = _Subscriber();
    final sink = StreamController<Uint8List>.broadcast();
    final storage = _LiveStorage();
    addTearDown(sink.close);
    var env = makeLiveEnv(
      sink: sink,
      subscriber: subscriber,
      runtime: _LiveRuntime(),
      storage: storage,
      discoveryStore: discovery,
      connectivityModule: nativeModule('test.connectivity', []),
      log: log,
    );
    env = defineVar(
      'props',
      IrObject({'id': IrString('old'), 'keep': IrInteger(1)}),
      env,
    );
    env = defineVar('daemon', IrObject({'project': IrString('new')}), env);
    final module = load(
      Platform.environment['REACTHOME_SCREEN_FIXTURE'] ??
          'test/glue/fixtures/screen.project.glue',
    );
    expect(module.exports, contains('project-screen'));
    final home = module.body.whereType<IrList>().singleWhere(
      (form) =>
          form.elements.length > 1 &&
          form.elements[1] is IrList &&
          (form.elements[1] as IrList).elements.first == IrSymbol('home'),
    );
    final expression = calls(home, 'merge').single;
    final value = runEvalSimple(
      eval(expression),
      env,
    ).match((e) => fail('$e'), (v) => v.$1);
    expect(value, IrObject({'id': IrString('new'), 'keep': IrInteger(1)}));
  });
}
