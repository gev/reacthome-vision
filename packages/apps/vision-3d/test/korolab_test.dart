import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:vision/glue/app.dart';
import 'package:vision/glue/discovery_store.dart';
import 'package:vision/glue/extract.dart';
import 'package:vision/glue/runtime/scope.dart';
import 'package:vision/glue/widgets/glue_widget.dart';
import 'package:vision/widgets/entry_point.dart';
import 'package:vision_3d/scene_runtime.dart';
import 'package:vision_3d/viewport_3d.dart';
import 'package:watcher/watcher.dart';

void main() {
  testWidgets('Korolab door and covers change independently', (tester) async {
    final code = Directory('examples/korolab').absolute;
    registerCustomWatcher(
      'korolab-test',
      (path, {pollingDelay}) =>
          path == code.path ? PollingDirectoryWatcher(path) : null,
      null,
    );
    final store = DiscoveryStore();
    addTearDown(store.dispose);
    final root = Directory.systemTemp.createTempSync('korolab');
    addTearDown(() => root.deleteSync(recursive: true));
    final driver = (await tester.runAsync(() async {
      final driver = createSceneOrchestrator(
        path: root,
        codePath: code.path,
        discoveryStore: store,
      );
      final ready = Completer<void>();
      driver.reactiveRuntime.addListener(() {
        if (!ready.isCompleted) ready.complete();
      });
      await ready.future.timeout(const Duration(seconds: 10));
      return driver;
    }))!;
    addTearDown(driver.dispose);
    final runtime = driver.reactiveRuntime;
    final args = IrObject({});
    final app = runEval(
      eval(mainEntryPoint(args)),
      runtime.runtime,
    ).match((error) => fail('$error'), (result) => result);
    expect(extractLast<App>(app.$1)?.routes, contains('index'));
    await tester.pumpWidget(
      Scope(
        log: driver.log,
        reactiveRuntime: runtime,
        child: MaterialApp(
          home: Scaffold(
            body: GlueWidget(
              expression: IrList([IrSymbol('controls'), args]),
              env: app.$2.env,
            ),
          ),
        ),
      ),
    );
    Future<void> tap(String label) async {
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.pump();
    }

    // Exercise the real controls and inspect the resulting scene without a GPU.
    Viewport3d view() =>
        runEval(eval(IrList([IrSymbol('overview'), args])), app.$2).match(
          (error) => fail('$error'),
          (result) => extractLast<Viewport3d>(result.$1)!,
        );
    final opened = view().shape.build();
    await tap('Закрыть дверь');
    expect(find.text('Открыть дверь'), findsOneWidget);
    final closed = view().shape.build();
    expect(closed.vertexCount, opened.vertexCount);
    double front(Viewport3d scene) {
      final mesh = scene.shape.build();
      var maxZ = 0.0;
      for (
        var i = 2;
        i < mesh.vertices.length;
        i += mesh.layout.floatsPerVertex
      ) {
        if (mesh.vertices[i] > maxZ) maxZ = mesh.vertices[i];
      }
      return maxZ;
    }

    expect(front(view()), lessThan(0.5));
    await tap('Поставить пластроны');
    expect(find.text('Открыть дверь'), findsOneWidget);
    expect(view().shape.build().vertexCount, greaterThan(opened.vertexCount));
    await tap('Открыть дверь');
    expect(front(view()), greaterThan(1.3));
    await tap('Снять пластроны');
    expect(view().shape.build().vertices, orderedEquals(opened.vertices));
    await tester.pumpWidget(const SizedBox());
  });
}
