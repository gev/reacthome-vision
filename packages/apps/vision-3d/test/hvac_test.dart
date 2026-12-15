import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:vision/glue/app.dart';
import 'package:vision/glue/discovery_store.dart';
import 'package:vision/glue/extract.dart';
import 'package:vision/widgets/entry_point.dart';
import 'package:vision_3d/scene_runtime.dart';
import 'package:vision_3d/viewport_3d.dart';
import 'package:watcher/watcher.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('loads the HVAC example and builds its colored assembly', () async {
    final root = await Directory.systemTemp.createTemp('hvac');
    addTearDown(() => root.delete(recursive: true));
    final code = Directory('${root.path}/glue')..createSync();
    for (final file in Directory(
      'examples/hvac',
    ).listSync().whereType<File>()) {
      if (file.path.endsWith('.glue')) {
        file.copySync('${code.path}/${file.uri.pathSegments.last}');
      }
    }
    registerCustomWatcher(
      'hvac-test',
      (path, {pollingDelay}) =>
          path == code.path ? PollingDirectoryWatcher(path) : null,
      null,
    );
    final store = DiscoveryStore();
    addTearDown(store.dispose);
    final driver = createSceneOrchestrator(
      path: root,
      codePath: code.path,
      discoveryStore: store,
    );
    addTearDown(driver.dispose);
    final runtime = driver.reactiveRuntime;
    Future<void> nextChange() {
      final ready = Completer<void>();
      void loaded() {
        runtime.removeListener(loaded);
        ready.complete();
      }

      runtime.addListener(loaded);
      return ready.future.timeout(const Duration(seconds: 10));
    }

    await nextChange();
    Viewport3d overview() {
      final args = IrObject({});
      final app = runEval(
        eval(mainEntryPoint(args)),
        runtime.runtime,
      ).match((error) => fail('$error'), (result) => result);
      expect(extractLast<App>(app.$1)?.routes, contains('index'));
      return runEval(eval(IrList([IrSymbol('overview'), args])), app.$2).match(
        (error) => fail('$error'),
        (result) => extractLast<Viewport3d>(result.$1)!,
      );
    }

    final data = overview().shape.build();
    expect(data.vertexCount, greaterThan(0));
    expect(data.vertices.every((v) => v.isFinite), isTrue);
    expect(data.indices.every((i) => i < data.vertexCount), isTrue);
    final colors = <(double, double, double)>{};
    final v = data.vertices;
    for (
      var i = data.layout.floatOffsetOf('color');
      i < v.length;
      i += data.layout.floatsPerVertex
    ) {
      colors.add((v[i], v[i + 1], v[i + 2]));
    }
    expect(colors.length, greaterThan(10));

    final supply = File('${code.path}/supply.glue');
    final changed = nextChange();
    supply.writeAsStringSync(
      supply.readAsStringSync().replaceFirst('#197AFF', '#44CC88'),
    );
    await changed;
    final edited = overview().shape.build();
    expect(edited.indices, orderedEquals(data.indices));
    expect(edited.vertices, isNot(orderedEquals(data.vertices)));
  });
}
