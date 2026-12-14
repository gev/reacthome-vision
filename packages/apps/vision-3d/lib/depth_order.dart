import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter3d/flutter3d.dart';

/// For opaque assemblies viewed mainly from the front or back. Order the
/// triangles once at upload, leaving vertex attributes and winding untouched.
final class DepthOrderedShape extends Shape {
  const DepthOrderedShape(this.source);

  final Shape source;

  @override
  String get name => source.name;

  @override
  MeshData build({VertexLayout layout = VertexLayout.standard}) {
    final mesh = source.build(layout: layout);
    final v = mesh.vertices, indices = mesh.indices;
    if (indices.isEmpty || mesh.clusters != null) return mesh;
    final stride = layout.floatsPerVertex;
    var extent = 0.0;
    for (var i = 2; i < v.length; i += stride) {
      extent = math.max(extent, v[i].abs());
    }
    if (extent == 0 || !extent.isFinite) return mesh;

    // Stable counting sort. The projected winding selects the viewing side:
    // front faces run from +Z to -Z and rear faces from -Z to +Z.
    const half = 1024;
    final scale = half / extent;
    final offsets = Uint32List(2 * half + 1);
    final keys = Uint16List(indices.length ~/ 3);
    for (var i = 0; i < indices.length; i += 3) {
      final a = indices[i] * stride;
      final b = indices[i + 1] * stride;
      final c = indices[i + 2] * stride;
      final normalZ =
          (v[b] - v[a]) * (v[c + 1] - v[a + 1]) -
          (v[b + 1] - v[a + 1]) * (v[c] - v[a]);
      final z = normalZ < 0
          ? -math.max(v[a + 2], math.max(v[b + 2], v[c + 2]))
          : math.min(v[a + 2], math.min(v[b + 2], v[c + 2]));
      final bucket = half - (z * scale).round();
      keys[i ~/ 3] = bucket;
      offsets[bucket] += 3;
    }
    var next = 0;
    for (var i = 0; i < offsets.length; i++) {
      final count = offsets[i];
      offsets[i] = next;
      next += count;
    }
    final sorted = Uint32List(indices.length);
    for (var i = 0; i < indices.length; i += 3) {
      final key = keys[i ~/ 3];
      final out = offsets[key];
      sorted[out] = indices[i];
      sorted[out + 1] = indices[i + 1];
      sorted[out + 2] = indices[i + 2];
      offsets[key] += 3;
    }
    return MeshData(
      layout: layout,
      vertices: v,
      indices: sorted,
      morphTargets: mesh.morphTargets,
    );
  }
}
