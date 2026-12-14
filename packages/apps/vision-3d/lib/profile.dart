import 'dart:math' as math;

import 'package:flutter3d/flutter3d.dart';
import 'package:flutter3d_mesh/flutter3d_mesh.dart';

final class Circle2d {
  Circle2d(this.x, this.y, this.radius) {
    if (radius < 0) throw const FormatException('Negative radius');
  }
  final double x, y, radius;

  Iterable<Vector3> samples() sync* {
    if (radius == 0) {
      yield Vector3(x, y, 0);
      return;
    }
    for (var i = 0; i < 96; i++) {
      final t = 2 * math.pi * i / 96;
      yield Vector3(x + radius * math.cos(t), y + radius * math.sin(t), 0);
    }
  }
}

// Andrew's monotone chain returns a counterclockwise convex polygon.
List<Vector3> hull2d(Iterable<Circle2d> circles) {
  final points = circles.expand((c) => c.samples()).toList()
    ..sort((a, b) => a.x == b.x ? a.y.compareTo(b.y) : a.x.compareTo(b.x));
  List<Vector3> chain(Iterable<Vector3> input) {
    final result = <Vector3>[];
    for (final point in input) {
      while (result.length >= 2) {
        final a = result[result.length - 2], b = result.last;
        if ((b - a).cross(point - b).z > 0) break;
        result.removeLast();
      }
      result.add(point);
    }
    if (result.isNotEmpty) result.removeLast();
    return result;
  }

  return [...chain(points), ...chain(points.reversed)];
}

EditMesh extrudeProfile(List<Vector3> loop, double depth, double bevel) {
  final n = loop.length;
  if (n < 3 || bevel < 0 || 2 * bevel >= depth) {
    throw const FormatException('Invalid profile or bevel');
  }
  final center = loop.reduce((a, b) => a + b) / n.toDouble();
  final inward = <Vector3>[];
  for (var i = 0; i < n; i++) {
    final a = (loop[i] - loop[(i + n - 1) % n]).normalized();
    final b = (loop[(i + 1) % n] - loop[i]).normalized();
    if (a.cross(b).z < -0.005) {
      throw const FormatException('Expected convex profile');
    }
    inward.add(Vector3(-a.y - b.y, a.x + b.x, 0) / (1 + a.dot(b)));
  }
  // Keep the bevel from turning an edge inside out on tight corners.
  for (var i = 0; i < n; i++) {
    final j = (i + 1) % n;
    final edge = loop[j] - loop[i];
    final shrink = (inward[i] - inward[j]).dot(edge);
    if (shrink > 0) bevel = math.min(bevel, 0.95 * edge.length2 / shrink);
  }
  final points = <Vector3>[];
  final faces = <List<int>>[];
  void ring(double inset, double z) {
    final k = points.length;
    for (var i = 0; i < n; i++) {
      points.add(loop[i] + inward[i] * inset + Vector3(0, 0, z));
      final j = (i + 1) % n;
      if (k > 0) faces.add([k - n + i, k - n + j, k + j, k + i]);
    }
  }

  final half = depth / 2;
  for (final side in [-1, 1]) {
    final steps = bevel == 0 ? 0 : 5;
    for (var i = 0; i <= steps; i++) {
      final angle = steps == 0
          ? 0.0
          : (side < 0 ? steps - i : i) * math.pi / (2 * steps);
      ring(
        bevel * (1 - math.cos(angle)),
        side * (half - bevel + bevel * math.sin(angle)),
      );
    }
  }
  final front = points.length - n;
  final backCenter = points.length;
  points.addAll([center + Vector3(0, 0, -half), center + Vector3(0, 0, half)]);
  for (var i = 0; i < n; i++) {
    final j = (i + 1) % n;
    faces.add([backCenter, j, i]);
    faces.add([backCenter + 1, front + i, front + j]);
  }
  return EditMesh.fromFaces(points, faces);
}
