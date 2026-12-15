import 'dart:async';
import 'dart:io';

import 'package:flutter3d_mesh/flutter3d_mesh.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:vision/glue/app.dart';
import 'package:vision/glue/discovery_store.dart';
import 'package:vision/glue/extract.dart';
import 'package:vision/glue/lib/canvas_module.dart';
import 'package:vision/widgets/entry_point.dart';
import 'package:vision_3d/scene_runtime.dart';
import 'package:watcher/watcher.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('reloads the exported solid after a Glue edit', () async {
    final root = await Directory.systemTemp.createTemp('vision3d');
    addTearDown(() => root.delete(recursive: true));
    final code = Directory('${root.path}/glue')..createSync();
    for (final name in ['main', 'model']) {
      File('glue/$name.glue').copySync('${code.path}/$name.glue');
    }
    final store = DiscoveryStore();
    addTearDown(store.dispose);
    // The test sandbox cannot deliver macOS FSEvents.
    registerCustomWatcher(
      'scene-test',
      (path, {pollingDelay}) =>
          path == code.path ? PollingDirectoryWatcher(path) : null,
      null,
    );
    final original = canvasModule.definitions.toList();
    final driver = createSceneOrchestrator(
      path: root,
      codePath: code.path,
      discoveryStore: store,
    );
    addTearDown(driver.dispose);
    expect(
      canvasModule.definitions.take(original.length),
      orderedEquals(original),
    );
    final runtime = driver.reactiveRuntime;
    expect(runtime.runtime.registry, isNot(contains('ffi.vision.scene')));
    expect(runtime.runtime.importCache, isNot(contains('ffi.vision.scene')));
    Future<void> nextChange() {
      final ready = Completer<void>();
      void done() {
        runtime.removeListener(done);
        ready.complete();
      }

      runtime.addListener(done);
      return ready.future.timeout(const Duration(seconds: 10));
    }

    await nextChange();
    final args = IrObject({});
    final app = runEval(eval(mainEntryPoint(args)), runtime.runtime);
    app.match((error) => fail('$error'), (result) {
      expect(extractLast<App>(result.$1)?.routes, contains('index'));
    });

    final imported = runEval(
      eval(IrList([IrSymbol('import'), IrSymbol('model')])),
      runtime.runtime,
    ).match((error) => fail('$error'), (result) => result.$2);
    double volume() {
      final call = IrList([IrSymbol('part'), args]);
      return runEval(eval(call), imported).match(
        (error) => fail('$error'),
        (result) => extractLast<EditMesh>(result.$1)!.signedVolume.abs(),
      );
    }

    final initial = volume();
    expect(initial, closeTo(5.63, 0.02));
    final model = File('${code.path}/model.glue');
    final rounded = nextChange();
    model.writeAsStringSync(
      model.readAsStringSync().replaceFirst(
        'left-base-radius 0.35',
        'left-base-radius 0.6',
      ),
    );
    await rounded;
    expect(volume(), lessThan(initial));
    final changed = nextChange();
    model.writeAsStringSync(
      model.readAsStringSync().replaceFirst('(def depth 1)', '(def depth 1.5)'),
    );
    await changed;
    expect(volume(), greaterThan(initial));
  });
}
