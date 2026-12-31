import 'dart:math' as math;

import 'package:flutter3d/flutter3d.dart';
import 'package:flutter3d_mesh/flutter3d_mesh.dart';
import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue/module.dart';
import 'package:vision_3d/assembly.dart';
import 'package:vision_3d/depth_order.dart';
import 'package:vision_3d/profile.dart';
import 'package:vision_3d/sections/model.dart';
import 'package:vision_3d/viewport_3d.dart';

final sceneModule = nativeModule('vision.scene', [
  (
    'circle-2d',
    _binding((p) => Circle2d(p.offset('x'), p.offset('y'), p.offset('radius'))),
  ),
  (
    'hull-2d',
    IrSpecial(
      (args) => sequenceAll(args.map(eval).toList()).bind((values) {
        final circles = values.map(to<Circle2d>).whereType<Circle2d>().toList();
        if (circles.length != values.length || circles.isEmpty) {
          return throwError(wrongArgumentType(['Expected circles']));
        }
        return Eval.pure(IrNativeValue(Value(hull2d(circles))));
      }),
    ),
  ),
  (
    'extrude-3d',
    _binding((p) {
      final profile = to<List<Vector3>>(p.properties['profile']);
      if (profile == null) {
        throw const FormatException('Expected convex profile');
      }
      return extrudeProfile(profile, p.size('depth'), p.offset('bevel'));
    }),
  ),
  (
    'box-3d',
    _binding(
      (p) => EditMesh.cuboid(
        size: Vector3(p.size('width'), p.size('height'), p.size('depth')),
      ),
    ),
  ),
  (
    'sphere-3d',
    _binding((p) => ParametricSphere(radius: p.size('radius')).toEditMesh()),
  ),
  (
    'cylinder-3d',
    _binding((p) {
      final radius = p.size('radius');
      return ParametricCylinder(
        radiusTop: radius,
        radiusBottom: radius,
        height: p.size('height'),
      ).toEditMesh();
    }),
  ),
  (
    'translate-3d',
    _binding((p) {
      final mesh = EditMesh.fromBytes(p.solid('solid').toBytes());
      final delta = Vector3(p.offset('x'), p.offset('y'), p.offset('z'));
      mesh.beginStep();
      for (var i = 0; i < mesh.vertexSlotCount; i++) {
        if (mesh.isVertexAlive(i)) {
          mesh.moveVertex(i, mesh.positionOf(i) + delta);
        }
      }
      mesh.endStep();
      return mesh;
    }),
  ),
  (
    'group-3d',
    IrSpecial(
      (args) => sequenceAll(args.map(eval).toList()).bind((values) {
        final parts = values.map(_shape).whereType<Shape>().toList();
        if (parts.isEmpty || parts.length != values.length) {
          return throwError(wrongArgumentType(['Expected solids or groups']));
        }
        return Eval.pure(IrNativeValue(Value(Assembly(parts))));
      }),
    ),
  ),
  (
    'place-3d',
    _binding((p) {
      final child = _shape(p.properties['solid']);
      if (child == null) throw const FormatException('Expected :solid');
      double scale(String key) => p.properties[key] == null ? 1 : p.size(key);
      double angle(String key) => p.offset(key) * math.pi / 180;
      final matrix =
          Matrix4.translationValues(p.offset('x'), p.offset('y'), p.offset('z'))
            ..rotateY(angle('yaw'))
            ..rotateX(angle('pitch'))
            ..rotateZ(angle('roll'))
            ..scaleByDouble(scale('sx'), scale('sy'), scale('sz'), 1);
      return Placement(child, matrix, p.tint('color'));
    }),
  ),
  ('difference-3d', _boolean(CsgOperation.subtract)),
  ('union-3d', _boolean(CsgOperation.union)),
  ('intersection-3d', _boolean(CsgOperation.intersect)),
  (
    'scene-3d',
    _binding((p) {
      final solid = p.properties['solid'];
      final yaw = p.properties['yaw'] == null
          ? 0.36
          : p.offset('yaw') * math.pi / 180;
      final pitch = p.properties['pitch'] == null
          ? 0.2
          : p.offset('pitch') * math.pi / 180;
      final distance = p.properties['distance'] == null ? 5.0 : p.size('distance');
      final sections = to<SectionScene>(solid);
      if (sections != null) {
        final flag = p.properties['markings'];
        final markings = flag == null ? true : toBool(flag);
        if (markings == null) {
          throw const FormatException('Expected boolean :markings');
        }
        return sectionViewport(
          sections,
          yaw: yaw,
          pitch: pitch,
          distance: distance,
          markings: markings,
        );
      }
      final assembly = to<Shape>(solid);
      final sort = p.properties['sort-z'] == const IrBool(true);
      return Viewport3d(
        shape: assembly == null
            ? SolidShape(p.solid('solid'), p.tint('from'), p.tint('to'))
            : sort
            ? DepthOrderedShape(assembly)
            : assembly,
        yaw: yaw,
        pitch: pitch,
        distance: distance,
      );
    }),
  ),
]);

Shape? _shape(Ir? value) {
  final mesh = to<EditMesh>(value);
  return mesh == null ? to<Shape>(value) : SolidShape(mesh, null, null);
}

Ir _boolean(CsgOperation operation) => _binding((p) {
  final result = booleanOp(p.solid('a'), p.solid('b'), operation);
  if (result == null) {
    throw FormatException('Empty result or polygon limit exceeded: $operation');
  }
  return result.mesh;
});

Ir _binding(Object Function(IrObject) build) => IrNativeFunc((arg) {
  if (arg is! IrObject) {
    return throwError(wrongArgumentType(['Expected named arguments']));
  }
  try {
    return Eval.pure(IrNativeValue(Value(build(arg))));
  } on FormatException catch (error) {
    return throwError(wrongArgumentType([error.message]));
  }
});

extension on IrObject {
  LinearColor? tint(String key) {
    final value = properties[key];
    if (value is! IrString) return null;
    final rgb = int.parse(value.value.replaceFirst('#', ''), radix: 16);
    return LinearColor.fromSrgb(
      (rgb >> 16) / 255,
      ((rgb >> 8) & 255) / 255,
      (rgb & 255) / 255,
    );
  }

  double size(String key) {
    final n = toDouble(properties[key]);
    if (n == null || !n.isFinite || n <= 0) {
      throw FormatException('Expected positive :$key');
    }
    return n;
  }

  double offset(String key) {
    if (properties[key] == null) return 0;
    final n = toDouble(properties[key]);
    if (n == null || !n.isFinite) throw FormatException('Invalid :$key');
    return n;
  }

  EditMesh solid(String key) =>
      to<EditMesh>(properties[key]) ??
      (throw FormatException('Expected solid :$key'));
}
