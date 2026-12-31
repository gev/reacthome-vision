import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:glue/compile.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue/lib/bool.dart';
import 'package:glue/lib/builtin.dart';
import 'package:glue/module.dart';
import 'package:glue/parse.dart';
import 'package:vision_3d/sections/drawing.dart';
import 'package:vision_3d/sections/model.dart';
import 'package:vision_3d/sections/module.dart';
import 'package:vision_3d/sections/order.dart';
import 'package:vision_3d/sections/painter.dart';

const block = '''
  (extrude-x :width 6 :color "#202020"
    :profile (
      (edge-yz :y 0 :z 0 :color "#223344")
      (edge-yz :y 4 :z 0 :color "#334455")
      (edge-yz :y 4 :z 2 :color "#445566" :pitch 3
        :drawing (("#112233" ((0 0) (2 0) (0 2))))
        :marking (("#884422" (:center (3 1) :radius 0.5))))
      (edge-yz :y 0 :z 2 :color "#556677")))
''';

SectionScene evaluate(String source) {
  final expression = parseGlue(source).match(
    (error) => throw FormatException(error.toString()),
    compile,
  );
  return runEvalSimple(
    eval(expression),
    envFromModules([builtinModule, boolModule, sectionModule]),
  ).match(
    (error) => throw StateError(error.toString()),
    (result) => to<SectionScene>(result.$1)!,
  );
}

const turned = '''
  (revolve-z :profile (
    (edge-yz :y 0 :z 0 :color "#202020")
    (edge-yz :y 5 :z 0 :color "#333333")
    (edge-yz :y 5 :z 2 :color "#444444")
    (edge-yz :y 3 :z 4 :color "#555555"
      :marking (("#884422" (:center (4 3) :radius 0.5))))))
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('revolved bands project as discs with reversible artwork', () {
    final scene = evaluate(turned);
    expect(scene.parts.single, isA<Revolution>());
    final front = Drawing2d.front(scene);
    expect(front.size, const Size.square(10));
    expect(front.paths.first.$2.contains(Offset.zero), isFalse);
    expect(front.paths[1].$2.getBounds().width, 6);
    expect(front.paths.last.$2.getBounds().center, const Offset(6, 5));
    final flipped = SectionScene([scene.parts.single.place(1, 2, 0, true)]);
    final paths = Drawing2d.front(flipped).paths;
    expect(paths.last.$2.getBounds().center, const Offset(4, 5));
    for (final angle in [-1.5, -0.5, 0.0, 0.5, 1.5]) {
      final recorder = PictureRecorder();
      SectionPainter(scene, 0.3, angle, 1)
          .paint(Canvas(recorder), const Size.square(160));
      recorder.endRecording().dispose();
    }
  });

  test('revolved profiles reject negative radii and inverted bands', () {
    for (final invalid in [
      turned.replaceFirst(':y 0', ':y 1'),
      turned.replaceFirst(':y 5', ':y -1'),
      turned.replaceFirst(':z 2', ':z 0'),
      turned.replaceFirst(':z 4', ':z 1'),
      turned.replaceFirst(':z 2', ':z 2 :pitch 1'),
    ]) {
      expect(() => evaluate(invalid), throwsStateError);
    }
  });

  test('a Z extrusion preserves a through bore and an open notch', () {
    const source = '''
      (extrude-z :height 2 :color "#202020"
        :outline ((0 0) (2 0) (2 1) (4 1) (4 0) (6 0) (6 4) (0 4))
        :holes ((:center (1 2) :radius 0.5)))
    ''';
    final plate = evaluate(source).parts.single as Extrusion;
    expect(plate.x, 3);
    expect(plate.footprint, hasLength(2));
    final moved = SectionScene([plate.place(3, 5, 1, true)]);
    final front = Drawing2d.front(moved);
    expect(front.size, const Size(6, 4));
    final path = front.paths.single.$2;
    expect(path.contains(const Offset(5, 2)), isFalse);
    expect(path.contains(const Offset(3, 0.5)), isFalse);
    expect(path.contains(const Offset(3, 2)), isTrue);
    for (final angle in [-1.4, -0.5, 0.0, 0.5, 1.4]) {
      final recorder = PictureRecorder();
      SectionPainter(moved, 0.3, angle, 1)
          .paint(Canvas(recorder), const Size.square(160));
      recorder.endRecording().dispose();
    }
    expect(() => evaluate(source.replaceFirst(':height 2', ':height 0')), throwsStateError);
    expect(() => evaluate(source.replaceFirst('(1 2)', '(8 2)')), throwsStateError);
  });

  test('rounding follows the Z axis and preserves face coordinates', () {
    final rounded = block.replaceFirst(':width 6', ':width 6 :radius-z 1');
    final scene = evaluate(rounded);
    final front = Drawing2d.front(scene);
    expect(front.paths.first.$2.contains(const Offset(0.1, 0.1)), isFalse);
    expect(front.paths.first.$2.contains(const Offset(1, 1)), isTrue);
    expect(front.paths[1].$2.contains(const Offset(0.1, 0.1)), isFalse);
    final moved = scene.parts.single.place(1, 2, 3, true) as Extrusion;
    expect(moved.radiusZ, 1);
    for (final angle in [-1.4, 0.0, 0.7]) {
      final recorder = PictureRecorder();
      SectionPainter(scene, 0.6, angle, 1)
          .paint(Canvas(recorder), const Size.square(160));
      recorder.endRecording().dispose();
    }
    for (final invalid in [
      rounded.replaceFirst(':radius-z 1', ':radius-z -1'),
      rounded.replaceFirst(':radius-z 1', ':radius-z 2'),
      rounded.replaceFirst(':y 4 :z 2', ':y 4 :z 3'),
    ]) {
      expect(() => evaluate(invalid), throwsStateError);
    }
  });

  test('openings project the enclosed scene on either side of the box', () {
    const insert = '''
      (extrude-x :width 2 :color "#202020"
        :profile (
          (edge-yz :y 1 :z 0.3 :color "#909090")
          (edge-yz :y 3 :z 0.3 :color "#909090")
          (edge-yz :y 3 :z 1 :color "#00AA00")
          (edge-yz :y 1 :z 1 :color "#909090")))
    ''';
    const window = ':openings-z (((2 1) (3 1) (3 3) (2 3)))';
    final source = block.replaceFirst(':width 6', ':width 6 $window :inside $insert');
    final scene = evaluate(source);
    final box = scene.parts.single as Extrusion;
    final front = Drawing2d.front(scene);
    final inner = front.paths.firstWhere((p) => p.$1 == const Color(0xff00aa00));
    expect(inner.$2.contains(const Offset(2.5, 2)), isTrue);
    expect(inner.$2.contains(const Offset(3.5, 2)), isFalse);
    final moved = box.place(1, 2, 0, true) as Extrusion;
    final back = Drawing2d.front(SectionScene([moved]));
    final reversed = back.paths.firstWhere((p) => p.$1 == const Color(0xff00aa00));
    expect(reversed.$2.contains(const Offset(3.5, 2)), isTrue);
    for (final angle in [-1.4, 0.0, 0.7]) {
      final recorder = PictureRecorder();
      SectionPainter(scene, 0.5, angle, 1)
          .paint(Canvas(recorder), const Size.square(160));
      recorder.endRecording().dispose();
    }
    for (final invalid in [
      source.replaceFirst(window, ''),
      source.replaceFirst('(2 1)', '(-1 1)'),
      source.replaceFirst(':width 2', ':width 10'),
    ]) {
      expect(() => evaluate(invalid), throwsStateError);
    }
  });

  test('Glue builds a profile with repeated artwork and a single overlay', () {
    final part = evaluate(block).parts.single;
    final face = part.profile[2];
    expect(face.pitch, 3);
    expect(face.drawing.single.$2.contains(const Offset(0.5, 0.5)), isTrue);
    expect(face.marking.single.$2.contains(const Offset(3, 1)), isTrue);
    expect(
      () => evaluate(block.replaceFirst(':pitch 3', ':pitch 4')),
      throwsStateError,
    );
  });

  test('placement composes translation and a half turn', () {
    final scene = evaluate('''
      (assemble-parts
        $block
        (place-part :solid (place-part :solid $block :x 1 :y 2 :z 3)
          :reverse true :x 5 :y 6 :z 7))
    ''');
    expect(scene.parts, hasLength(2));
    final moved = scene.parts.last;
    expect((moved.x, moved.y, moved.z), (4.0, 4.0, 10.0));
    expect(moved.reversed, isTrue);
    expect(moved.profile.length, scene.parts.first.profile.length);
  });

  test('the camera determines drawing order along all three axes', () {
    final a = evaluate(block).parts.single;
    final x = a.place(6, 0, 0, false);
    final y = a.place(0, 4, 0, false);
    final z = a.place(0, 0, 2, false);
    expect(backToFront([x, a], 1, 0, 0), orderedEquals([a, x]));
    expect(backToFront([a, y], 0, -1, 0), orderedEquals([y, a]));
    expect(backToFront([z, a], 0, 0, 1), orderedEquals([a, z]));
    expect(backToFront([a, z], 0, 0, -1), orderedEquals([z, a]));
  });

  test('flat drawing uses SVG coordinates, repeats and markings', () {
    final scene = evaluate(block);
    final front = Drawing2d.front(scene);
    expect(front.size, const Size(6, 4));
    expect(front.paths, hasLength(4));
    expect(front.paths[0].$2.getBounds(), const Rect.fromLTWH(0, 0, 6, 4));
    expect(front.paths[1].$2.getBounds(), const Rect.fromLTWH(0, 0, 2, 2));
    expect(front.paths[2].$2.getBounds(), const Rect.fromLTWH(3, 0, 2, 2));
    expect(front.paths.last.$2.getBounds(), const Rect.fromLTWH(2.5, 0.5, 1, 1));
    final recorder = PictureRecorder();
    front.draw(Canvas(recorder), const Rect.fromLTWH(20, 30, 240, 160));
    recorder.endRecording().dispose();
  });

  test('a sloped face scales artwork vertically like the SVG projection', () {
    // The face is 5 mm long with 4 mm visible in the flat view.
    final scene = evaluate(block.replaceFirst(':y 4 :z 2', ':y 4 :z 5'));
    final front = Drawing2d.front(scene);
    expect(front.size, const Size(6, 4));
    final triangle = front.paths[2].$2.getBounds();
    expect(triangle.left, 3);
    expect(triangle.width, 2);
    expect(triangle.height, closeTo(1.6, 1e-6));
    final label = front.paths.last.$2.getBounds();
    expect(label.center.dx, 3);
    expect(label.center.dy, closeTo(0.8, 1e-6));
    expect(label.height, closeTo(0.8, 1e-6));
  });

  test('front projection reverses both axes and sorts overlapping faces', () {
    final blockPart = evaluate(block).parts.single;
    final raised = blockPart.place(0, 4, 2, true);
    final front = Drawing2d.front(SectionScene([raised, blockPart]));
    expect(front.paths, hasLength(8));
    expect(front.paths[5].$2.getBounds(), const Rect.fromLTWH(4, 2, 2, 2));
    expect(front.paths.last.$2.getBounds(), const Rect.fromLTWH(2.5, 2.5, 1, 1));
  });

  test('projection renders a stand-alone solid on a canvas', () {
    final recorder = PictureRecorder();
    final painter = SectionPainter(evaluate(block), 0.5, 0.3, 1);
    painter.paint(Canvas(recorder), const Size(240, 160));
    recorder.endRecording().dispose();
  });
}
