import 'package:flutter3d/flutter3d.dart';
import 'package:flutter3d_mesh/flutter3d_mesh.dart';
import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue/module.dart';
import 'package:vision_3d/profile.dart';
import 'package:vision_3d/viewport_3d.dart';

final sceneModule = nativeModule('ffi.vision.scene', [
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
  ('difference-3d', _boolean(CsgOperation.subtract)),
  ('union-3d', _boolean(CsgOperation.union)),
  ('intersection-3d', _boolean(CsgOperation.intersect)),
  (
    'scene-3d',
    _binding(
      (p) => Viewport3d(
        shape: SolidShape(p.solid('solid'), p.tint('from'), p.tint('to')),
        distance: p.properties['distance'] == null ? 5 : p.size('distance'),
      ),
    ),
  ),
]);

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
