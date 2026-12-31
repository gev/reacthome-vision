import 'dart:math' as math;
import 'dart:ui' hide Scene;

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter3d/flutter3d.dart'
    show BackendId, CameraNode, CameraView, DeviceRequest, Renderer, Scene,
        SolidColorTexture, Vector3;
import 'package:flutter3d_app/flutter3d_app.dart' show platformDevices;
import 'package:glue/compile.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue/lib/bool.dart';
import 'package:glue/lib/builtin.dart';
import 'package:glue/module.dart';
import 'package:glue/parse.dart';
import 'package:vision_3d/sections/drawing.dart';
import 'package:vision_3d/sections/mesh.dart';
import 'package:vision_3d/sections/model.dart';
import 'package:vision_3d/sections/module.dart';
import 'package:vision_3d/sections/view.dart';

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


SectionGeometry checked(SectionScene scene) {
  final geometry = SectionGeometry(scene);
  for (final shape in geometry.shapes) {
    final data = shape.build();
    expect(shape.build(), same(data));
    final stride = data.layout.floatsPerVertex;
    final values = data.vertices;
    Vector3 read(int i) => Vector3(values[i], values[i + 1], values[i + 2]);
    for (var i = 0; i < values.length; i += stride) {
      expect(read(i + 3).length, closeTo(1, 1e-5));
      expect(values[i + 6], inInclusiveRange(0, 1));
      expect(values[i + 7], inInclusiveRange(0, 1));
    }
    for (var i = 0; i < data.indices.length; i += 3) {
      final a = data.indices[i] * stride;
      final b = data.indices[i + 1] * stride;
      final c = data.indices[i + 2] * stride;
      final normal = (read(b) - read(a)).cross(read(c) - read(a));
      expect(normal.dot(read(a + 3)), greaterThan(0));
    }
  }
  return geometry;
}

// Probe the same triangles that participate in the hardware depth test.
double? depthAt(SectionGeometry geometry, Vector3 start, Vector3 direction) {
  double? nearest;
  for (final shape in geometry.shapes) {
    final data = shape.data;
    Vector3 vertex(int i) {
      final j = data.indices[i] * data.layout.floatsPerVertex;
      return Vector3(data.vertices[j], data.vertices[j + 1], data.vertices[j + 2]);
    }
    for (var i = 0; i < data.indices.length; i += 3) {
      final a = vertex(i);
      final u = vertex(i + 1) - a, v = vertex(i + 2) - a;
      final p = direction.cross(v);
      final det = u.dot(p);
      if (det < 1e-9) continue;
      final t = start - a;
      final x = t.dot(p) / det;
      final q = t.cross(u);
      final y = direction.dot(q) / det;
      if (x < -1e-6 || y < -1e-6 || x + y > 1.000001) continue;
      final depth = v.dot(q) / det;
      if (depth >= 0 && (nearest == null || depth < nearest)) nearest = depth;
    }
  }
  return nearest;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('nested relief cuts the face and raises a metal insert inside it', () {
    const source = '''
      (extrude-x :width 10 :color "#202020"
        :profile (
          (edge-yz :y -5 :z 0 :color "#202020")
          (edge-yz :y 5 :z 0 :color "#202020")
          (edge-yz :y 5 :z 4 :color "#202020"
            :relief (
              (:outline ((1 1) (9 1) (9 9) (1 9)) :depth 3 :color "#141414"
                :relief (
                  (:outline ((4 4) (6 4) (6 6) (4 6))
                    :depth 1 :color "#CCCCCC" :metallic true)))))
          (edge-yz :y -5 :z 4 :color "#202020")))
    ''';
    final scene = evaluate(source);
    final mesh = checked(scene);
    expect(mesh.shapes.map((s) => s.finish), contains(SectionFinish.metal));
    double? depth(double x) => depthAt(mesh, Vector3(x, 3, 0), Vector3(0, -1, 0));
    expect(depth(0.95), closeTo(2.6, 1e-5));
    expect(depth(0.5), closeTo(3.2, 1e-5));
    expect(depth(0), closeTo(2.8, 1e-5));
    final paths = Drawing2d.front(scene).paths;
    expect(paths.last.$1, const Color(0xffcccccc));
    expect(paths.last.$2.getBounds(), const Rect.fromLTRB(4, 4, 6, 6));
    final contact = source.replaceFirst(
      ':metallic true', ':material "copper" :wall-material "plastic"',
    );
    final finishes = checked(evaluate(contact)).shapes.map((s) => s.finish);
    expect(finishes, unorderedEquals([
      SectionFinish.matte, SectionFinish.copper, SectionFinish.plastic,
    ]));
    for (final invalid in [
      contact.replaceFirst('"plastic"', '"unknown"'),
      contact.replaceFirst(':material', ':metallic true :material'),
      source.replaceFirst(':depth 3', ':depth -1'),
      source.replaceFirst('(4 4)', '(0 0)'),
    ]) {
      expect(() => evaluate(invalid), throwsStateError);
    }
  });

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
    final mesh = checked(flipped);
    expect(mesh.shapes.single.data.indexCount, 96 * 6 * 3);
  });

  test('the metallic finish follows a placed disc through rotation', () {
    final scene = evaluate(turned.replaceFirst(':profile', ':metallic true :profile'));
    final part = scene.parts.single.place(1, 2, 0, true) as Revolution;
    expect(part.metallic, isTrue);
    expect((evaluate(turned).parts.single as Revolution).metallic, isFalse);
    final mesh = checked(SectionScene([part]));
    expect(mesh.shapes.single.finish, SectionFinish.metal);
    expect(
      () => evaluate(turned.replaceFirst(':profile', ':metallic 2 :profile')),
      throwsStateError,
    );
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

  test('one fixed projection frames a complete orbit above the center', () {
    final mesh = checked(evaluate(block));
    final buffer = mesh.shapes.single.build();
    const distance = 6.2;
    final frustum = SectionCamera.projection(
      size: const Size(800, 600),
      radius: mesh.radius,
      distance: distance,
      centerY: 0.39,
      zoom: 1,
    );
    expect(frustum.tanUp / (frustum.tanUp - frustum.tanDown), closeTo(0.39, 1e-9));
    for (var i = 0; i < 36; i++) {
      final camera = SectionCamera(i * math.pi / 18, (i - 18) / 12);
      expect((camera.view * distance).length, closeTo(distance, 1e-5));
      for (var j = 0; j < buffer.vertices.length; j += buffer.layout.floatsPerVertex) {
        final v = buffer.vertices;
        final p = Vector3(v[j], v[j + 1], v[j + 2]);
        final depth = distance - camera.view.dot(p);
        expect(depth, inInclusiveRange(frustum.near, frustum.far));
        expect(camera.right.dot(p) / depth,
            inInclusiveRange(frustum.tanLeft, frustum.tanRight));
        expect(camera.up.dot(p) / depth,
            inInclusiveRange(frustum.tanDown, frustum.tanUp));
      }
    }
  });

  test('a model swap replaces all meshes before the next frame', () async {
    final device = await platformDevices().openById(
      BackendId.cpu,
      const DeviceRequest(width: 8, height: 8),
    );
    addTearDown(device.dispose);
    final renderer = Renderer.create(device: device);
    addTearDown(renderer.dispose);
    final scene = Scene();
    final camera = scene.add(CameraNode()..setPosition(0, 0, 5));
    final view = CameraView(camera: camera);
    addTearDown(view.dispose);
    final model = SectionModel(scene, renderer);
    addTearDown(model.dispose);

    final copper = SectionGeometry(evaluate(
      block.replaceFirst(':width', ':end-material "copper" :width'),
    ));
    final metal = SectionGeometry(evaluate(
      turned.replaceFirst(':profile', ':metallic true :profile'),
    ));
    for (final geometry in [copper, metal, copper]) {
      final texture = SolidColorTexture.white.upload(device);
      model.replace(geometry, texture);
      expect(scene.root.children, hasLength(2));
      expect(camera.parent, same(scene.root));
      expect(model.radius, geometry.radius);
      expect(scene.meshes, hasLength(geometry.shapes.length));
      expect(scene.meshes.map((m) => m.material.albedo), everyElement(same(texture)));
      renderer.render(width: 8, height: 8, scene: scene, views: [view]);
    }
  });

  test('only the polished face gets the glass shader and flat art stays clean', () {
    const source = '''
      (extrude-x :width 10 :color "#000000"
        :profile (
          (edge-yz :y -5 :z 0 :color "#000000")
          (edge-yz :y 5 :z 0 :color "#000000")
          (edge-yz :y 5 :z 1 :color "#000000" :material "glass")
          (edge-yz :y -5 :z 1 :color "#000000")))
    ''';
    final glass = evaluate(source);
    final matte = evaluate(source.replaceFirst('glass', 'matte'));
    expect(glass.parts.single.profile[2].material, FaceMaterial.glass);
    expect(matte.parts.single.profile[2].material, FaceMaterial.matte);
    expect(() => evaluate(source.replaceFirst('glass', 'unknown')), throwsStateError);
    final flat = Drawing2d.front(glass);
    expect(flat.paths.single.$1, const Color(0xff000000));
    expect(flat.paths.single.$2.getBounds(), const Rect.fromLTWH(0, 0, 10, 10));

    final groups = checked(glass).shapes;
    expect(groups, hasLength(2));
    final polished = groups.singleWhere((s) => s.finish == SectionFinish.glass);
    expect(polished.data.indexCount, 6);
    expect(checked(matte).shapes.single.finish, SectionFinish.matte);
  });

  test('X end caps and revolved bands keep their own finishes', () {
    final sided = evaluate(block.replaceFirst(':width', ':end-material "copper" :width'));
    final placed = sided.parts.single.place(1, 2, 3, true) as Extrusion;
    expect(placed.endMaterial, FaceMaterial.copper);
    expect(checked(SectionScene([placed])).shapes.map((s) => s.finish),
        unorderedEquals([SectionFinish.copper, SectionFinish.matte]));
    final rings = evaluate(turned.replaceFirst(':color', ':material "steel" :color'));
    expect(checked(rings).shapes.map((s) => s.finish),
        unorderedEquals([SectionFinish.steel, SectionFinish.matte]));
  });

  test('anodized plates use the same material on both caps and walls', () {
    const source = '''
      (extrude-z :height 4 :outline ((-5 -4) (5 -4) (5 4) (-5 4))
        :holes ((:center (0 0) :radius 1))
        :color "#14191D" :material "anodized-aluminum")
    ''';
    final plate = evaluate(source);
    final finish = checked(plate).shapes.single.finish;
    expect(finish, SectionFinish.anodizedAluminum);
    expect(finish.metallic, 0.72);
    expect(finish.roughness, 0.43);
    expect(Drawing2d.front(plate).paths.single.$1, const Color(0xff14191d));
    final exposed = evaluate(source.replaceFirst(
      ':color', ':top-material "aluminum" :color',
    ));
    expect(checked(exposed).shapes.map((s) => s.finish),
        unorderedEquals([SectionFinish.anodizedAluminum, SectionFinish.aluminum]));
    expect(() => evaluate(source.replaceFirst('anodized-aluminum', 'other')), throwsStateError);
  });

  test('a Z extrusion preserves a through bore and an open notch', () {
    const source = '''
      (extrude-z :height 2 :color "#202020"
        :outline ((0 0) (2 0) (2 1) (4 1) (4 0) (6 0) (6 4) (0 4))
        :bottom-marking (("#115599" (:center (1 3) :radius 0.2)))
        :holes ((:center (1 2) :radius 0.5)))
    ''';
    final plate = evaluate(source).parts.single as Extrusion;
    expect(plate.x, 3);
    expect(plate.profile.first.marking.single.$1, const Color(0xff115599));
    expect(plate.footprint, hasLength(2));
    final moved = SectionScene([plate.place(3, 5, 1, true)]);
    final front = Drawing2d.front(moved);
    expect(front.size, const Size(6, 4));
    final path = front.paths.single.$2;
    expect(path.contains(const Offset(5, 2)), isFalse);
    expect(path.contains(const Offset(3, 0.5)), isFalse);
    expect(path.contains(const Offset(3, 2)), isTrue);
    final geometry = checked(moved);
    final down = Vector3(0, -1, 0);
    expect(depthAt(geometry, Vector3(2 / 3, 3, 0), down), isNull);
    expect(depthAt(geometry, Vector3(0, 3, -0.5), down), isNull);
    expect(depthAt(geometry, Vector3(0, 3, 0), down), isNotNull);
    expect(() => evaluate(source.replaceFirst(':height 2', ':height 0')), throwsStateError);
    expect(() => evaluate(source.replaceFirst('(1 2)', '(8 2)')), throwsStateError);
  });

  test('adjacent Z and X extrusions keep their shared plane', () {
    final scene = evaluate('''
      (assemble-parts
        (extrude-z :height 5 :color "#303030"
          :outline ((-10 -29.5) (10 -29.5) (10 -27.8) (-10 -27.8)))
        (extrude-x :width 2 :color "#404040"
          :profile ((edge-yz :y -27.8 :z 0 :color "#404040")
                    (edge-yz :y -26.4 :z 0 :color "#404040")
                    (edge-yz :y -26.4 :z 5 :color "#404040")
                    (edge-yz :y -27.8 :z 5 :color "#404040")))
        (extrude-z :height 5 :color "#202020"
          :outline (:center (6 -22.5) :radius 3.9)))
    ''');
    final [wall, lip, post] = scene.parts;
    expect(wall.profile[1].y, lip.profile[0].y);
    expect(post.profile[0].y, closeTo(lip.profile[1].y, 1e-12));
    checked(scene);
  });

  test('a frame occludes a post even when the post centre is closer', () {
    final scene = evaluate('''
      (assemble-parts
        (extrude-z :height 4 :color "#303030"
          :outline ((-9 -6) (9 -6) (9 6) (-9 6))
          :holes (((-8 -5) (8 -5) (8 5) (-8 5))))
        (extrude-z :height 4 :color "#202020"
          :outline (:center (4 -2) :radius 1)))
    ''');
    final mesh = checked(scene);
    for (var degrees = 0; degrees < 360; degrees += 5) {
      final angle = degrees * math.pi / 180;
      final ray = Vector3(math.cos(angle), 0, math.sin(angle));
      final start = Vector3(4 / 9, 0, 2 / 9) - ray * 3;
      final t = depthAt(mesh, start, ray)!;
      final hit = start + ray * t;
      expect(math.max(hit.x.abs(), hit.z.abs() * 1.5), closeTo(1, 1e-5));
    }
  });

  test('a post inside a frame is visible only through the open cap', () {
    final scene = evaluate('''
      (assemble-parts
        (extrude-z :height 4 :color "#aa2222"
          :outline ((-5 -5) (5 -5) (5 5) (-5 5))
          :holes (((-4 -4) (4 -4) (4 4) (-4 4))))
        (extrude-z :height 4 :color "#22aa22"
          :outline (:center (0 -2) :radius 1)))
    ''');
    final mesh = checked(scene);
    final down = Vector3(0, -1, 0);
    expect(depthAt(mesh, Vector3(0, 3, 0), down), isNull);
    expect(depthAt(mesh, Vector3(0, 3, 0.4), down), closeTo(2.6, 1e-6));
    expect(depthAt(mesh, Vector3(0, 0, 3), Vector3(0, 0, -1)), closeTo(2, 1e-6));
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
    checked(SectionScene([moved]));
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
    final mesh = checked(scene);
    final down = Vector3(0, -1, 0);
    expect(depthAt(mesh, Vector3(-1 / 6, 3, 0), down), closeTo(3, 1e-6));
    expect(depthAt(mesh, Vector3(1 / 6, 3, 0), down), closeTo(3 - 1 / 3, 1e-6));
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

  test('the artwork atlas can be rasterized before device upload', () async {
    final geometry = checked(evaluate(block));
    final image = await geometry.atlas.rasterize();
    expect(image.width, greaterThan(0));
    expect(image.height, greaterThan(0));
    image.dispose();
  });
}
