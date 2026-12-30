import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show PathFillType;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glue/compile.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue/lib/bool.dart';
import 'package:glue/lib/builtin.dart';
import 'package:glue/lib/math/arithmetic.dart';
import 'package:glue/lib/module.dart';
import 'package:glue/module.dart';
import 'package:glue/module/registration.dart';
import 'package:glue/module/registry.dart';
import 'package:glue/parse.dart';
import 'package:glue/runtime.dart';
import 'package:vision_3d/equipment/module.dart';
import 'package:vision_3d/equipment/painter.dart';
import 'package:vision_3d/equipment/view.dart';

EquipmentView loadView() {
  Ir parse(String text) =>
      parseGlue(text).match((e) => throw StateError(e.toString()), compile);
  var runtime = Runtime.initial(envFromModules([
    builtinModule,
    moduleModule,
    boolModule,
    arithmeticModule,
    equipmentModule,
  ]));
  final root = Directory('examples/equipment').resolveSymbolicLinksSync();
  for (final entity in Directory(root).listSync(recursive: true, followLinks: false)) {
    if (entity is! File || !entity.path.endsWith('.glue')) continue;
    final module = parseModule(parse(entity.readAsStringSync())).match(
      (e) => throw StateError(e),
      (value) => value,
    );
    reregisterModule(runtime.registry, module);
  }

  Ir run(String expr) {
    final (result, updated) = runEval(eval(parse(expr)), runtime).match(
      (e) => throw StateError(e.toString()),
      (value) => value,
    );
    runtime = updated;
    return result;
  }

  run('(import dins.relay12)');
  return to<EquipmentView>(run('(equipment-view :solid relay12)'))!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('shared Relay12 geometry and artwork', () {
    final parts = loadView().model.parts;
    expect(parts, hasLength(14));
    expect(parts.first.width, 110);
    expect(parts.first.profile, hasLength(12));
    expect(parts.first.profile.where((edge) => edge.marking.isNotEmpty), hasLength(3));
    expect(parts.skip(1).where((p) => p.width == 10), hasLength(12));
    expect(parts.last.width, 20);
    expect(parts.last.x, 41.22);
    expect(parts.where((p) => p.reversed), hasLength(7));
    final ys = [
      for (final part in parts)
        for (final edge in part.profile) part.y + part.sign * edge.y,
    ];
    expect(ys.reduce(math.max) - ys.reduce(math.min), closeTo(91.98, 1e-6));
    expect(parts.first.profile.map((e) => e.z).reduce(math.max), 68.3);
  });

  test('numeric contours close automatically and keep the holes in labels', () {
    final parts = loadView().model.parts;
    final port = parts[1].profile[1].drawing.first.$2;
    expect(port.contains(const Offset(2.5, 10)), isTrue);
    expect(port.contains(const Offset(0.1, 10)), isFalse);
    final screw = parts[1].profile[2].drawing[2].$2;
    expect(screw.contains(const Offset(2.5, 5.3)), isTrue);
    expect(screw.contains(const Offset(4.6, 5.3)), isFalse);
    final text = parts.first.profile[6].marking.single.$2;
    expect(text.fillType, PathFillType.evenOdd);
    expect(text.computeMetrics().length, 9);
  });

  testWidgets('front, orbit and markings use the same scene', (tester) async {
    final view = loadView();
    await tester.pumpWidget(MaterialApp(home: view));
    final drawing = find.byWidgetPredicate(
      (widget) => widget is CustomPaint && widget.painter is EquipmentPainter,
    );
    EquipmentPainter current() =>
        tester.widget<CustomPaint>(drawing).painter! as EquipmentPainter;
    await tester.tap(find.text('Спереди'));
    await tester.pumpAndSettle();
    expect(current().elevation, math.pi / 2);
    await tester.tap(find.text('Маркировка'));
    await tester.pumpAndSettle();
    expect(current().ink, isFalse);
    await tester.drag(drawing, const Offset(80, -70));
    await tester.pumpAndSettle();
    expect(current().yaw, isNot(0));
    expect(current().model, same(view.model));
    expect(tester.takeException(), isNull);
  });
}
