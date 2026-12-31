import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Color, Offset, Rect;

import 'package:flutter3d/flutter3d.dart';
import 'package:vision_3d/sections/atlas.dart';
import 'package:vision_3d/sections/model.dart';
import 'package:vision_3d/sections/triangles.dart';

enum SectionFinish {
  matte(0, 0.84),
  glass(0, 0.22),
  metal(0.88, 0.18),
  anodizedAluminum(0.72, 0.43),
  aluminum(0.90, 0.32),
  plastic(0, 0.62),
  copper(0.96, 0.27),
  steel(0.90, 0.22);

  const SectionFinish(this.metallic, this.roughness);
  final double metallic;
  final double roughness;

  static SectionFinish fromMaterial(FaceMaterial material) => switch (material) {
    FaceMaterial.matte => matte,
    FaceMaterial.glass => glass,
    FaceMaterial.metal => metal,
    FaceMaterial.anodizedAluminum => anodizedAluminum,
    FaceMaterial.aluminum => aluminum,
    FaceMaterial.plastic => plastic,
    FaceMaterial.copper => copper,
    FaceMaterial.steel => steel,
  };
}

/// One immutable indexed mesh per finish. Orbit changes never rebuild a mesh.
final class SectionShape extends Shape {
  const SectionShape(this.finish, this.data);
  final SectionFinish finish;
  final MeshData data;

  @override
  String get name => 'Sections (${finish.name})';

  @override
  MeshData build({VertexLayout layout = VertexLayout.standard}) =>
      data.convertedTo(layout);
}

/// A camera-independent compilation of the runtime scene. Positions start in
/// millimetres. Rotate (X,Y,Z) to (X,Z,-Y) to put the product's Z axis up.
final class SectionGeometry {
  SectionGeometry(SectionScene scene) {
    final builder = _Builder(atlas);
    for (final part in scene.parts) {
      builder.add(part);
    }
    if (builder.batches.isEmpty) throw const FormatException('Empty scene');
    final low = List.filled(3, double.infinity);
    final high = List.filled(3, double.negativeInfinity);
    for (final batch in builder.batches.values) {
      final values = batch.vertices;
      for (var i = 0; i < values.length; i += 8) {
        for (var j = 0; j < 3; j++) {
          low[j] = math.min(low[j], values[i + j]);
          high[j] = math.max(high[j], values[i + j]);
        }
      }
    }
    final size = Vector3(high[0] - low[0], high[1] - low[1], high[2] - low[2]);
    final span = math.max(size.x, math.max(size.y, size.z));
    if (span <= 0) throw const FormatException('Empty scene bounds');
    shapes = [
      for (final entry in builder.batches.entries)
        SectionShape(entry.key, entry.value.finish(low, high, span, atlas)),
    ];
    radius = math.sqrt(builder.batches.values
        .map((batch) => batch.radiusSquared)
        .reduce(math.max));
  }

  final atlas = SectionAtlas();
  late final double radius;
  late final List<SectionShape> shapes;
}

final class _Batch {
  final vertices = <double>[];
  final indices = <int>[];
  double radiusSquared = 0;

  void triangle(int a, int b, int c) => indices.addAll([a, b, c]);

  void quad(int a, int b, int c, int d) => indices.addAll([a, b, c, a, c, d]);

  MeshData finish(List<double> low, List<double> high, double span, SectionAtlas atlas) {
    for (var i = 0; i < vertices.length; i += 8) {
      for (var j = 0; j < 3; j++) {
        vertices[i + j] = (2 * vertices[i + j] - low[j] - high[j]) / span;
      }
      final x = vertices[i], y = vertices[i + 1], z = vertices[i + 2];
      radiusSquared = math.max(radiusSquared, x * x + y * y + z * z);
      vertices[i + 6] /= atlas.width;
      vertices[i + 7] /= atlas.height;
    }
    return MeshData(
      layout: VertexLayout.positionNormalTexcoord,
      vertices: Float32List.fromList(vertices),
      indices: Uint32List.fromList(indices),
    ).convertedTo(VertexLayout.standard);
  }
}

final class _Face {
  const _Face(this.batch, this.part, this.tile);

  final _Batch batch;
  final SectionPart part;
  final Rect tile;

  int vertex(double x, double y, double z, double nx, double ny, double nz,
      [double u = 0.5, double v = 0.5]) {
    final sign = part.sign;
    final index = batch.vertices.length ~/ 8;
    batch.vertices.addAll([
      part.x + x * sign, part.z + z, -part.y - y * sign,
      nx * sign, nz, -ny * sign,
      tile.left + u * tile.width, tile.top + v * tile.height,
    ]);
    return index;
  }
}

final class _Builder {
  _Builder(this.atlas);
  final SectionAtlas atlas;
  final batches = <SectionFinish, _Batch>{};

  _Face _face(SectionPart part, SectionEdge edge, double w, double h) {
    final finish = part is Revolution && part.metallic
        ? SectionFinish.metal
        : SectionFinish.fromMaterial(edge.material);
    return _Face(batches.putIfAbsent(finish, _Batch.new), part,
        atlas.tile(edge.color, edge, w, h));
  }

  _Face _plain(Extrusion part, Color color, FaceMaterial material) => _Face(
    batches.putIfAbsent(SectionFinish.fromMaterial(material), _Batch.new),
    part, atlas.tile(color),
  );

  void add(SectionPart part) {
    if (part is Revolution) {
      _revolve(part);
    } else if (part is Extrusion) {
      if (part.footprint != null || part.radiusZ > 0 || part.openingLoops.isNotEmpty) {
        _plate(part);
      } else {
        _extrude(part);
      }
      for (final child in part.contents) {
        add(child);
      }
    }
  }

  void _extrude(Extrusion part) {
    final edges = part.profile;
    final half = part.width / 2;
    final end = _plain(part, part.endColor, part.endMaterial);
    int cap(Offset p, double side) => end.vertex(side * half, p.dx, p.dy, side, 0, 0);
    triangulateLoops([[for (final e in edges) Offset(e.y, e.z)]], (a, b, c) {
      end.batch.triangle(cap(a, 1), cap(b, 1), cap(c, 1));
      end.batch.triangle(cap(a, -1), cap(c, -1), cap(b, -1));
    });
    for (var i = 0; i < edges.length; i++) {
      final a = edges[i], b = edges[(i + 1) % edges.length];
      final dy = b.y - a.y, dz = b.z - a.z;
      final length = Offset(dy, dz).distance;
      if (a.relief.isNotEmpty) {
        _reliefFace(part, a, b);
        continue;
      }
      final face = _face(part, a, part.width, length);
      int corner(SectionEdge edge, double u, double v) => face.vertex(
        u == 0 ? -half : half, edge.y, edge.z, 0, dz / length, -dy / length, u, v,
      );
      face.batch.quad(corner(a, 0, 0), corner(b, 0, 1),
          corner(b, 1, 1), corner(a, 1, 0));
    }
  }

  // U runs along X. V follows the profile edge. A positive depth moves
  // inward, so the top triangles wind in reverse UV order.
  void _reliefFace(Extrusion part, SectionEdge a, SectionEdge b) {
    final width = part.width, step = a.pitch ?? part.width;
    final length = Offset(b.y - a.y, b.z - a.z).distance;
    final dy = (b.y - a.y) / length, dz = (b.z - a.z) / length;
    final surface = _face(part, a, width, length);
    final count = (width / step).round();

    for (var i = 0; i < count; i++) {
      final x = i * step;
      int vertex(_Face face, Offset p, double depth, double nx, double ny, double nz) =>
          face.vertex(
            x + p.dx - width / 2,
            a.y + dy * p.dy - dz * depth,
            a.z + dz * p.dy + dy * depth,
            nx, ny, nz,
            (x + p.dx) / width, p.dy / length,
          );

      void cap(_Face face, List<Offset> rim, double depth, List<FaceRelief> features) {
        int at(Offset p) => vertex(face, p, depth, 0, dz, -dy);
        triangulateLoops([rim, for (final f in features) f.ring], (p, q, r) {
          face.batch.triangle(at(p), at(r), at(q));
        });
        for (final f in features) {
          cap(_plain(part, f.color, f.material), f.ring, f.depth, f.children);
          if (f.depth == depth) continue;
          final wall = _plain(part, f.wall, f.wallMaterial);
          final sign = (f.depth - depth).sign;
          var p = f.ring.last;
          for (final q in f.ring) {
            final d = q - p;
            final n = Offset(-d.dy, d.dx) * (sign / d.distance);
            int corner(Offset uv, double z) =>
                vertex(wall, uv, z, n.dx, n.dy * dy, n.dy * dz);
            wall.batch.quad(corner(p, depth), corner(p, f.depth),
                corner(q, f.depth), corner(q, depth));
            p = q;
          }
        }
      }

      final left = i == 0 ? part.radiusZ : 0.0;
      final right = i + 1 == count ? step - part.radiusZ : step;
      cap(surface, [
        Offset(left, 0), Offset(right, 0),
        Offset(right, length), Offset(left, length),
      ], 0, a.relief);
    }
  }

  // Counterclockwise rim with smooth quarter circles. Vents are actual
  // openings in both caps and have inward-facing walls.
  List<List<Offset>> _boxLoops(Extrusion box) {
    final r = box.radiusZ, half = box.width / 2;
    final lo = box.profile.first.y, hi = box.profile[1].y;
    final ring = <Offset>[];
    void arc(double x, double y, int start) {
      for (var i = 0; i <= (r == 0 ? 0 : 8); i++) {
        final t = math.pi * (start + i) / 16;
        ring.add(Offset(x + r * math.cos(t), y + r * math.sin(t)));
      }
    }
    arc(half - r, lo + r, -8);
    arc(half - r, hi - r, 0);
    arc(r - half, hi - r, 8);
    arc(r - half, lo + r, 16);
    final loops = [ring];
    for (final opening in box.openingLoops) {
      final hole = [for (final p in opening) Offset(p.dx - half, hi - p.dy)];
      var area = 0.0;
      var last = hole.last;
      for (final p in hole) {
        area += last.dx * p.dy - last.dy * p.dx;
        last = p;
      }
      loops.add(area > 0 ? hole.reversed.toList() : hole);
    }
    return loops;
  }

  void _plate(Extrusion part) {
    final [base, back, lid, front] = part.profile;
    final width = part.width, depth = back.y - base.y;
    final loops = part.footprint ?? _boxLoops(part);
    final top = _face(part, lid, width, depth);
    final bottom = _face(part, base, width, depth);
    int upper(Offset p) => top.vertex(p.dx, p.dy, lid.z, 0, 0, 1,
        0.5 + p.dx / width, (back.y - p.dy) / depth);
    int lower(Offset p) => bottom.vertex(p.dx, p.dy, base.z, 0, 0, -1,
        0.5 + p.dx / width, (p.dy - base.y) / depth);
    triangulateLoops(loops, (a, b, c) {
      top.batch.triangle(upper(a), upper(b), upper(c));
      bottom.batch.triangle(lower(a), lower(c), lower(b));
    });
    final end = part.footprint == null
        ? _plain(part, part.endColor, part.endMaterial)
        : _face(part, back, width, lid.z - base.z);
    for (final ring in loops) {
      final outer = identical(ring, loops.first) && part.footprint == null;
      var a = ring.last;
      for (final b in ring) {
        final d = b - a;
        if (d.distanceSquared < 1e-16) {
          a = b;
          continue;
        }
        final normal = Offset(d.dy, -d.dx) / d.distance;
        final edge = outer && d.dy.abs() < 1e-8
            ? (normal.dy > 0 ? back : front)
            : null;
        if (edge != null && edge.relief.isNotEmpty) {
          _reliefFace(part, edge, normal.dy > 0 ? lid : base);
          a = b;
          continue;
        }
        final wall = edge == null ? end : _face(part, edge, width, lid.z - base.z);
        int corner(Offset p, bool high) {
          var n = normal;
          if (outer && part.radiusZ > 0) {
            final r = part.radiusZ;
            final axis = width / 2 - r;
            final center = Offset(
              p.dx.clamp(-axis, axis).toDouble(),
              p.dy.clamp(base.y + r, back.y - r).toDouble(),
            );
            n = (p - center) / r;
          }
          return wall.vertex(p.dx, p.dy, high ? lid.z : base.z, n.dx, n.dy, 0,
              0.5 + p.dx / width, high == (normal.dy > 0) ? 1.0 : 0.0);
        }
        wall.batch.quad(corner(a, false), corner(b, false), corner(b, true), corner(a, true));
        a = b;
      }
    }
  }

  void _revolve(Revolution part) {
    const steps = 96;
    final rings = part.profile;
    for (var i = 1; i < rings.length; i++) {
      final a = rings[i - 1], b = rings[i];
      final dr = b.y - a.y, dz = b.z - a.z;
      final length = Offset(dr, dz).distance;
      final double diameter = 2.0 * math.max(a.y, b.y);
      final face = _face(part, a, diameter, diameter);
      int point(SectionEdge edge, int j) {
        final t = j * 2 * math.pi / steps;
        final c = math.cos(t), s = math.sin(t);
        final x = c * edge.y, y = s * edge.y;
        return face.vertex(x, y, edge.z, c * dz / length, s * dz / length,
            -dr / length, 0.5 + x / diameter, 0.5 - y / diameter);
      }

      final low = [for (var j = 0; j < steps; j++) point(a, j)];
      final high = [for (var j = 0; j < steps; j++) point(b, j)];
      for (var j = 0; j < steps; j++) {
        final k = (j + 1) % steps;
        if (a.y > 0) face.batch.triangle(low[j], low[k], high[k]);
        if (b.y > 0) face.batch.triangle(low[j], high[k], high[j]);
      }
    }
  }
}
