import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Path, PathFillType, PointerDeviceKind;

import 'package:flutter_test/flutter_test.dart';
import 'package:glue/compile.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue/lib/module.dart';
import 'package:glue/module.dart';
import 'package:glue/module/registration.dart';
import 'package:glue/module/registry.dart';
import 'package:glue/parse.dart';
import 'package:glue/runtime.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vision/glue/env.dart';
import 'package:vision/glue/lib/state/listen.dart';
import 'package:vision/glue/lib/state/local_state.dart';
import 'package:vision/glue/lib/state/write.dart';
import 'package:vision/glue/lib/widgets/current_theme.dart';
import 'package:vision/glue/runtime/local/local_logger.dart';
import 'package:vision/glue/runtime/reactive_runtime.dart';
import 'package:vision/glue/runtime/scope.dart';
import 'package:vision/glue/widgets/glue_widget.dart';
import 'package:vision_3d/scene_module.dart';
import 'package:vision_3d/sections/assets.dart';
import 'package:vision_3d/sections/drawing.dart';
import 'package:vision_3d/sections/mesh.dart';
import 'package:vision_3d/sections/model.dart' show Extrusion, FaceMaterial, Revolution;
import 'package:vision_3d/sections/module.dart';
import 'package:vision_3d/sections/view.dart';

class _GalleryRuntime extends ReactiveRuntime {
  _GalleryRuntime(this.runtime) : super(log: LocalLogger());

  @override
  final Runtime runtime;

  @override
  void loadModule(String name) {}

  @override
  Future<Iterable<ModuleExpr>> preloadModules() async => [];
}

late final ModuleInfo images;

Widget loadScreen() {
  Ir parse(String text) =>
      parseGlue(text).match((e) => throw StateError(e.toString()), compile);
  // Evaluate the screen under MaterialApp, as the real Glue route does.
  final properties = IrNativeFunc((arg) => Eval.pure(arg));
  final route = IrSpecial((args) => getEnv().bind((env) {
    final screen = (args.single as IrObject).properties['screen']!;
    return Eval.pure(toIr(GlueWidget(expression: screen, env: env)));
  }));
  final base = envFromModules([
    sceneModule,
    images,
    sectionModule,
    drawingModule,
  ]).addAll(visionEnv);
  final env = envFromModules([
    moduleModule,
    nativeModule('test.state', [
      ('local-state', localState),
      ('listen', listen),
      ('write', write),
    ]),
    nativeModule('test.navigation', [
      ('app', properties),
      ('route', route),
      ('current-theme', currentTheme),
    ]),
  ]);
  var runtime = Runtime.initial(base.addAll(env));
  final root = Directory('examples/korolab-equipment').resolveSymbolicLinksSync();
  for (final entity in Directory(root).listSync(recursive: true, followLinks: false)) {
    if (entity is! File || !entity.path.endsWith('.glue')) continue;
    final module = parseModule(parse(entity.readAsStringSync())).match(
      (e) => throw StateError(e),
      (value) => value,
    );
    reregisterModule(runtime.registry, module);
  }

  Ir run(Ir expr) {
    final (result, updated) = runEval(eval(expr), runtime).match(
      (e) => throw StateError(e.toString()),
      (value) => value,
    );
    runtime = updated;
    return result;
  }

  run(parse('(import main)'));
  final args = IrObject({});
  final app = run(IrList([IrSymbol('main'), args])) as IrObject;
  final routes = app.properties['routes']! as IrObject;
  final index = run(IrList([routes.properties['index']!, args]));
  final host = _GalleryRuntime(runtime);
  addTearDown(host.dispose);
  return Scope(
    log: host.log,
    reactiveRuntime: host,
    child: MaterialApp(home: to<Widget>(index)!, darkTheme: ThemeData.dark()),
  );
}

Finder get drawing => find.byType(SectionView);

Finder get previews => find.byWidgetPredicate(
  (widget) => widget is CustomPaint && widget.painter is Drawing2dPainter,
);

Drawing2d front(WidgetTester tester, int index) =>
    (tester.widget<CustomPaint>(previews.at(index)).painter! as Drawing2dPainter)
        .drawing;

Future<void> selectPreview(WidgetTester tester, int index) async {
  await tester.ensureVisible(previews.at(index));
  await tester.tap(previews.at(index));
  await tester.pumpAndSettle();
}

SectionView current(WidgetTester tester) => tester.widget<SectionView>(drawing);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    images = await loadImageModule('examples/korolab-equipment');
  });

  testWidgets('shared Relay12 geometry and artwork', (tester) async {
    await tester.pumpWidget(loadScreen());
    await selectPreview(tester, 1);
    final parts = current(tester).model.parts;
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

  testWidgets('DIM12 uses the three-pole terminal and its own artwork', (
    tester,
  ) async {
    await tester.pumpWidget(loadScreen());
    final parts = current(tester).model.parts;
    expect(parts, hasLength(14));
    expect(parts.skip(1).map((part) => part.width), [
      ...List.filled(11, 10.0), 15.0, 20.0,
    ]);
    expect(parts[1].x, closeTo(-46.26261, 1e-5));
    expect(parts[7].x, closeTo(-46.33739, 1e-5));
    expect(parts[12].x, closeTo(16.2, 1e-5));
    expect(parts[13].x, closeTo(41.18261, 1e-5));
    expect(parts.where((part) => part.reversed), hasLength(7));
    final front = parts.first.profile[6];
    expect(front.drawing.last.$1, const Color(0xfffec2a8));
    expect(front.marking.single.$2.computeMetrics().length, 6);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Hub4 has two terminal rows and an Ethernet port', (tester) async {
    await tester.pumpWidget(loadScreen());
    await selectPreview(tester, 2);
    final parts = current(tester).model.parts;
    expect(parts.map((part) => part.width), [
      110, 15, 15, 15, 15, 10, 15, 30, 30, 20,
    ]);
    expect(parts.skip(1).take(5).every((part) => part.reversed), isTrue);
    expect(parts.skip(6).every((part) => !part.reversed), isTrue);
    final profile = parts.first.profile;
    expect(profile[3].marking.single.$2.computeMetrics().length, 40);
    expect(profile[6].drawing.last.$1, const Color(0xfffefea7));
    final rim = profile.last.relief.single;
    final path = Path()..addPolygon(rim.ring, true);
    expect(path.getBounds().width, 15);
    expect(path.getBounds().height, closeTo(12.5, 1e-5));
    final socket = rim.children.first;
    expect(socket.depth, 9);
    expect(socket.children, hasLength(8));
    expect(socket.children.every((p) => p.metallic && p.depth == 5.6), isTrue);
    expect(front(tester, 2).size.height, closeTo(91.98, 1e-6));
    expect(tester.takeException(), isNull);
  });

  testWidgets('LED12 has two PWM groups per row and a blue indicator', (
    tester,
  ) async {
    await tester.pumpWidget(loadScreen());
    await selectPreview(tester, 3);
    final parts = current(tester).model.parts;
    expect(parts, hasLength(14));
    for (final start in [1, 7]) {
      final row = parts.skip(start).take(6).toList();
      expect(row.every((part) => part.width == 10), isTrue);
      for (var i = 1; i < row.length; i++) {
        expect(row[i].x - row[i - 1].x, closeTo(i == 3 ? 14 : 12, 1e-6));
      }
    }
    expect(parts.last.width, 20);
    expect(parts.last.x, closeTo(41.22, 1e-6));
    expect(parts.first.profile[6].drawing.last.$1, const Color(0xff688df2));
    final preview = front(tester, 3);
    expect(preview.paths.any((p) => p.$1 == const Color(0xff688df2)), isTrue);
    expect(preview.size.height, closeTo(91.98, 1e-6));
    expect(tester.takeException(), isNull);
  });

  testWidgets('MIX12_6 has three input blocks and six relay outputs', (
    tester,
  ) async {
    await tester.pumpWidget(loadScreen());
    await selectPreview(tester, 4);
    final parts = current(tester).model.parts;
    expect(parts, hasLength(11));
    final inputs = parts.skip(1).take(3);
    expect(inputs.map((part) => part.x), [-36.3, -4.3, 27.7]);
    expect(inputs.every((part) => part.width == 30 && !part.reversed), isTrue);
    expect(parts.skip(4).take(6).every((part) => part.width == 10), isTrue);
    expect(parts.skip(4).every((part) => part.reversed), isTrue);
    expect(parts.last.width, 20);
    final face = parts.first.profile[6];
    expect(face.marking.single.$2.computeMetrics().length, 8);
    expect(face.drawing.last.$1, const Color(0xff90fefe));
    final preview = front(tester, 4);
    expect(preview.paths.any((p) => p.$1 == const Color(0xff90fefe)), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('SRV shows a green indicator and a side Ethernet port', (
    tester,
  ) async {
    await tester.pumpWidget(loadScreen());
    await selectPreview(tester, 5);
    final parts = current(tester).model.parts;
    expect(parts, hasLength(10));
    expect(parts.skip(1).take(4).every((part) => part.width == 15), isTrue);
    expect(parts[5].x, closeTo(46.22, 1e-6));
    final profile = parts.first.profile;
    expect(profile[6].marking.single.$2.computeMetrics().length, 4);
    expect(profile[6].drawing.last.$1, const Color(0xffa8fea8));
    expect(profile.last.relief.single.children.first.children, hasLength(8));
    final preview = front(tester, 5);
    expect(preview.paths.any((p) => p.$1 == const Color(0xffa8fea8)), isTrue);
    expect(preview.paths.any((p) => p.$1 == const Color(0xffc4a46c)), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Doppler heads fit the same base and LKG has one red ring', (
    tester,
  ) async {
    await tester.pumpWidget(loadScreen());
    await selectPreview(tester, 6);
    final flat = current(tester).model.parts;
    expect(flat.last.profile.last.z, 35.4);
    final plugs = flat.skip(5).take(3);
    expect(plugs.map((p) => p.profile.first.relief.length), [2, 4, 6]);
    expect(plugs.map((p) => p.profile[7].relief.length), [2, 4, 6]);
    expect(flat.first.profile.first.marking.single.$2.computeMetrics().length, 28);
    await selectPreview(tester, 7);
    final cone = current(tester).model.parts;
    expect(cone.last.profile.last.z, 57);
    expect(cone.first.profile, same(flat.first.profile));
    for (final index in [6, 7]) {
      final preview = front(tester, index);
      expect(preview.size, const Size(78.8, 78.8));
      expect(
        preview.paths.any((p) => p.$1 == const Color(0xffb3b0ae)),
        index == 7,
      );
    }
    await selectPreview(tester, 8);
    final lkg = front(tester, 8);
    expect(lkg.size, const Size(38, 38));
    final ring = lkg.paths.singleWhere((p) => p.$1 == const Color(0xfffe9292));
    expect(ring.$2.getBounds().width, 21);
    expect(tester.takeException(), isNull);
  });

  testWidgets('SoundBox has a rounded lid and four speaker plugs', (
    tester,
  ) async {
    await tester.pumpWidget(loadScreen());
    await selectPreview(tester, 9);
    final parts = current(tester).model.parts;
    expect(parts, hasLength(5));
    expect(parts.skip(1).every((part) => part.width == 10), isTrue);
    final lid = parts.first.profile[2];
    expect(lid.z, 40);
    expect(lid.marking.single.$2.computeMetrics().length, 19);
    final box = parts.first as Extrusion;
    expect(box.openings!.computeMetrics(), hasLength(114));
    final ports = box.profile[1].relief;
    expect(ports.first.children.first.children, hasLength(8));
    final power = ports.last.children.single;
    expect(power.depth, 10);
    expect(power.children, hasLength(2));
    expect(power.children.every((pin) => pin.metallic && pin.depth == 1.7), isTrue);
    expect(box.inside.map((part) => part.width), [86, 9, 9, 118, 9, 9]);
    for (final board in box.inside.where((part) => part.width > 10)) {
      expect(board.profile.first.drawing, isNotEmpty);
      expect(board.profile[2].drawing, isNotEmpty);
    }
    final preview = front(tester, 9);
    expect(preview.size.width, 160);
    expect(preview.size.height, closeTo(171.49, 1e-6));
    expect(preview.paths.any((p) => p.$1 == const Color(0xffb0aead)), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the gallery and orbit view share the TouchPanel asset', (
    tester,
  ) async {
    await tester.pumpWidget(loadScreen());
    await selectPreview(tester, 10);
    final scene = current(tester).model;
    final mounts = scene.parts.whereType<Revolution>();
    expect(mounts, hasLength(4));
    expect(mounts.every((m) => m.metallic && m.width == 20), isTrue);
    final contacts = scene.parts.whereType<Extrusion>()
        .where((p) => p.endColor == const Color(0xffc4a46c));
    expect(contacts, hasLength(16));
    expect(contacts.where((p) => p.y < -33.4), hasLength(8));
    expect(contacts.every((p) => p.x < -42 && p.x > -60), isTrue);
    final glass = scene.parts.last.profile[2];
    expect(glass.material, FaceMaterial.glass);
    final display = glass.image!;
    expect(display.image.width, 1125);
    expect(display.image.height, 715);
    expect(display.destination(255, 173), const Rect.fromLTWH(15, 15, 225, 143));
    final preview = front(tester, 10);
    expect(preview.size, const Size(258, 176));
    expect(preview.imageCount, 1);
    await tester.drag(drawing, const Offset(80, 120));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('MIX-H shows the closed controller and the lid lettering', (
    tester,
  ) async {
    await tester.pumpWidget(loadScreen());
    await selectPreview(tester, 11);
    final parts = current(tester).model.parts;
    final base = parts.first as Extrusion;
    final lid = parts.last as Extrusion;
    expect(base.footprint, hasLength(10));
    expect(base.capPath().contains(const Offset(95, 55)), isFalse);
    expect(base.capPath().contains(const Offset(95, 40)), isTrue);
    expect(base.capPath().contains(const Offset(14, 50)), isFalse);
    expect(parts.where((p) => p.z == 8.6), hasLength(9));
    expect(parts.where((p) => p.z == 26.1), hasLength(4));
    expect(lid.footprint, hasLength(5));
    expect(lid.z + lid.profile[2].z, 42.1);
    expect(lid.profile[2].marking.single.$2.computeMetrics(), hasLength(4));
    final walls = parts.where((p) => p.width == 185 && p.z == 7.1);
    expect(walls, hasLength(2));
    final posts = parts.where((p) => p.x.abs() == 88 && p.y.abs() == 22.5);
    final board = parts.singleWhere((p) => p.width == 180.6);
    final terminals = parts.where((p) => p.z == 8.6);
    expect(posts, hasLength(12));
    expect(terminals, hasLength(9));
    expect(board.z, lessThan(terminals.first.z));
    final mesh = SectionGeometry(current(tester).model);
    expect(terminals.every((p) => p.profile[2].relief.isNotEmpty), isTrue);
    expect(mesh.shapes.map((s) => s.finish), contains(SectionFinish.metal));
    expect(mesh.shapes.every((s) => s.data.indexCount > 0), isTrue);
    final preview = front(tester, 11);
    expect(preview.size, const Size(190, 59));
    final cover = preview.paths.lastWhere((p) => p.$1 == const Color(0xff3d3a39)).$2;
    expect(cover.contains(const Offset(95, 29.5)), isTrue);
    for (final x in [7.0, 183.0]) {
      for (final y in [7.0, 52.0]) {
        expect(cover.contains(Offset(x, y)), isFalse);
      }
    }
    expect(preview.paths.where((p) => p.$1 == const Color(0xffc2bfbd)), hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the Glass catalog shows complete switches with a common base', (
    tester,
  ) async {
    await tester.pumpWidget(loadScreen());
    expect(find.text('Bottom'), findsNothing);
    for (final (index, variant, buttons) in [
      (12, '2G', 2), (13, '4G', 4), (14, '4GD', 4), (15, '6G', 6),
    ]) {
      expect(find.text('Smart $variant'), findsOneWidget);
      expect(find.text('Top $variant'), findsNothing);
      await selectPreview(tester, index);
      final parts = current(tester).model.parts;
      final glass = parts.last;
      expect(parts.first.width, 52);
      expect((parts.first as Extrusion).footprint, hasLength(29));
      final pins = parts
          .expand((p) => p.profile.first.relief)
          .expand((well) => well.children)
          .expand((collar) => collar.children);
      expect(pins, hasLength(15));
      expect(pins.every((p) => p.metallic && p.depth == 1.6), isTrue);
      expect(parts.first.profile.first.marking, isNotEmpty);
      expect(glass.width, 100);
      expect(glass.z + glass.profile[2].z, closeTo(33.5, 1e-6));
      expect(glass.profile[2].material, FaceMaterial.glass);
      final preview = front(tester, index);
      expect(preview.size, const Size.square(100));
      expect(glass.profile[2].color, const Color(0xffc9c8c4));
      expect(preview.paths.where((p) => p.$1 == const Color(0xffffffff)), hasLength(buttons));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Glass tracks the theme without losing selection or orbit', (
    tester,
  ) async {
    final platform = tester.binding.platformDispatcher;
    addTearDown(platform.clearPlatformBrightnessTestValue);
    platform.platformBrightnessTestValue = Brightness.light;
    await tester.pumpWidget(loadScreen());
    await selectPreview(tester, 14);
    await tester.drag(drawing, const Offset(80, -70), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    final yaw = current(tester).yaw;

    for (final (mode, color) in [
      (Brightness.dark, const Color(0xff07090d)),
      (Brightness.light, const Color(0xffc9c8c4)),
    ]) {
      platform.platformBrightnessTestValue = mode;
      await tester.pumpAndSettle();
      final view = current(tester);
      expect(view.yaw, closeTo(yaw, 1e-6));
      final face = view.model.parts.last.profile[2];
      expect(face.color, color);
      expect(face.marking.where((p) => p.$1 == const Color(0xffffffff)), hasLength(4));
      expect(face.marking.any((p) => p.$1 == const Color(0xff5278ff)), isTrue);
      for (var index = 12; index < 16; index++) {
        expect(front(tester, index).paths.any((p) => p.$1 == color), isTrue);
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('numeric contours and holes in labels', (tester) async {
    await tester.pumpWidget(loadScreen());
    await selectPreview(tester, 1);
    final parts = current(tester).model.parts;
    final mouth = parts[1].profile[1].relief.first;
    expect(mouth.children.single.depth, 6.9);
    final well = parts[1].profile[2].relief.last;
    final screw = Path()..addPolygon(well.ring, true);
    expect(screw.contains(const Offset(2.5, 5.3)), isTrue);
    expect(screw.contains(const Offset(4.6, 5.3)), isFalse);
    expect(well.depth, 2.9);
    final base = well.children.single;
    expect(base.metallic, isTrue);
    expect(base.depth, 2.2);
    expect(base.children.map((land) => land.depth), [1.5, 1.5]);
    final text = parts.first.profile[6].marking.single.$2;
    expect(text.fillType, PathFillType.evenOdd);
    expect(text.computeMetrics().length, 9);
  });

  testWidgets('all catalog entries compile into static GPU buffers', (tester) async {
    await tester.pumpWidget(loadScreen());
    for (var i = 0; i < 16; i++) {
      await selectPreview(tester, i);
      final mesh = SectionGeometry(current(tester).model);
      expect(mesh.shapes.length, inInclusiveRange(1, 3));
      for (final shape in mesh.shapes) {
        final data = shape.build();
        expect(data.vertices.every((v) => v.isFinite), isTrue);
        expect(data.indices.every((j) => j < data.vertexCount), isTrue);
        expect(shape.build(), same(data));
      }
    }
  });

  testWidgets('Glue selects the camera and the shared orbit rotates the scene', (
    tester,
  ) async {
    await tester.pumpWidget(loadScreen());
    final initial = current(tester);
    expect(initial.yaw, closeTo(26 * math.pi / 180, 1e-6));
    expect(initial.elevation, closeTo(32 * math.pi / 180, 1e-6));
    expect(initial.centerY, closeTo(0.39, 1e-6));
    expect(initial.distance, closeTo(6.2, 1e-6));
    expect(drawing, findsOneWidget);
    expect(previews, findsNWidgets(16));
    expect(find.text('DIM12'), findsOneWidget);
    expect(find.text('Relay12'), findsOneWidget);
    expect(find.text('Hub4'), findsOneWidget);
    expect(find.text('LED12'), findsOneWidget);
    expect(find.text('MIX12_6'), findsOneWidget);
    expect(find.text('SRV'), findsOneWidget);
    expect(find.text('Doppler 1'), findsOneWidget);
    expect(find.text('Doppler 5'), findsOneWidget);
    expect(find.text('LKG'), findsOneWidget);
    expect(find.text('SoundBox'), findsOneWidget);
    expect(find.text('TouchPanel'), findsOneWidget);
    expect(find.text('MIX-H'), findsOneWidget);
    final first = front(tester, 0), second = front(tester, 1);
    final image = tester.getRect(previews.first);
    expect(image.size, const Size(120, 90));
    expect(tester.getTopLeft(find.text('DIM12')).dy - image.bottom, closeTo(12, 0.01));
    expect(first.size.width, closeTo(110, 1e-6));
    expect(first.size.height, closeTo(91.98, 1e-6));
    expect(first.paths.any((p) => p.$1 == const Color(0xfffec2a8)), isTrue);
    expect(second.paths.any((p) => p.$1 == const Color(0xfffea8fe)), isTrue);
    expect(tester.getRect(drawing).contains(image.center), isTrue);
    await tester.drag(
      drawing,
      const Offset(80, -70),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(current(tester).yaw, isNot(initial.yaw));
    expect(current(tester).distance, initial.distance);
    expect(current(tester).zoom, initial.zoom);
    expect(current(tester).centerY, initial.centerY);
    expect(current(tester).model, same(initial.model));
    final yaw = current(tester).yaw;
    await selectPreview(tester, 1);
    expect(current(tester).model.parts[12].width, 10);
    expect(current(tester).yaw, yaw);
    expect(front(tester, 0), same(first));
    expect(front(tester, 1), same(second));
    await selectPreview(tester, 0);
    expect(current(tester).model, same(initial.model));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a narrow window scrolls the strip without moving the camera', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(235, 480));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(loadScreen());
    final initial = current(tester);
    final scroll = find.byType(SingleChildScrollView);
    expect(tester.widget<SingleChildScrollView>(scroll).scrollDirection,
        Axis.horizontal);
    final before = tester.getCenter(previews.last).dx;
    await tester.drag(previews.first, const Offset(-145, 0));
    await tester.pumpAndSettle();
    expect(tester.getCenter(previews.last).dx, lessThan(before));
    expect(current(tester).model, same(initial.model));
    expect(current(tester).yaw, initial.yaw);
    expect(current(tester).zoom, initial.zoom);
    await selectPreview(tester, 1);
    expect(current(tester).model.parts[12].width, 10);
    expect(tester.takeException(), isNull);
  });
}
