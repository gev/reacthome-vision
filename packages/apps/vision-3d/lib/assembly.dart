import 'dart:math' as math;

import 'package:flutter3d/flutter3d.dart';

import 'package:flutter3d_mesh/flutter3d_mesh.dart';

final class SolidShape extends Shape {
  const SolidShape(this.mesh, this.from, this.to);
  final LinearColor? from, to;
  final EditMesh mesh;

  @override
  String get name => 'Glue solid';

  @override
  MeshData build({VertexLayout layout = VertexLayout.standard}) {
    final data = mesh.toMeshData(layout: layout);
    final a = from, b = to;
    final c = layout.floatOffsetOf('color');
    if (a == null || b == null || c < 0) return data;
    final v = data.vertices, stride = layout.floatsPerVertex;
    final pos = layout.floatOffsetOf('position');
    double axis(int i) => v[i + pos] + v[i + pos + 1] * 0.948;
    var lo = double.infinity, hi = double.negativeInfinity;
    for (var i = 0; i < v.length; i += stride) {
      lo = math.min(lo, axis(i));
      hi = math.max(hi, axis(i));
    }
    for (var i = 0; i < v.length; i += stride) {
      final t = hi == lo ? 0.0 : (axis(i) - lo) / (hi - lo);
      v[i + c] = a.r + (b.r - a.r) * t;
      v[i + c + 1] = a.g + (b.g - a.g) * t;
      v[i + c + 2] = a.b + (b.b - a.b) * t;
      v[i + c + 3] = 1;
    }
    return data;
  }
}

// Shared Glue prototypes and repeated groups only need one tessellation per
// build. The cache expires with this call, including after a live edit.
MeshData _buildAssembly(Shape root, VertexLayout layout) {
  final cache = Map<Object, MeshData>.identity();
  MeshData build(Shape shape) {
    final key = switch (shape) {
      SolidShape(:final mesh, from: null, to: null) => mesh,
      _ => shape,
    };
    return cache.putIfAbsent(
      key,
      () => switch (shape) {
        Assembly(:final children) => MeshData.merge(
          children.map(build).toList(),
        ),
        Placement(:final child) => shape._apply(build(child)),
        _ => shape.build(layout: layout),
      },
    );
  }

  return build(root);
}

/// Render a collection as one mesh without changing the topology of its parts.
final class Assembly extends Shape {
  Assembly(Iterable<Shape> children) : children = List.unmodifiable(children);

  final List<Shape> children;

  @override
  String get name => 'Glue assembly';

  @override
  MeshData build({VertexLayout layout = VertexLayout.standard}) =>
      _buildAssembly(this, layout);
}

final class Placement extends Shape {
  const Placement(this.child, this.transform, this.color);

  final Shape child;
  final Matrix4 transform;
  final LinearColor? color;

  @override
  String get name => 'Placed ${child.name}';

  @override
  MeshData build({VertexLayout layout = VertexLayout.standard}) =>
      _buildAssembly(this, layout);

  MeshData _apply(MeshData source) {
    final data = source.transformed(transform);
    final layout = data.layout;
    final offset = layout.floatOffsetOf('color');
    final tint = color;
    if (tint != null && offset >= 0) {
      final v = data.vertices;
      for (var i = offset; i < v.length; i += layout.floatsPerVertex) {
        v[i] = tint.r;
        v[i + 1] = tint.g;
        v[i + 2] = tint.b;
        v[i + 3] = 1;
      }
    }
    return data;
  }
}
