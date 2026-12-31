import 'dart:math' as math;
import 'dart:ui' show Color, Offset;

import 'package:vision_3d/sections/model.dart';

typedef _Span = (double, double);
typedef _Box = ({SectionPart part, List<_Span> spans, double depth});

/// Try axis-aligned cuts first. Diagonal XY cuts can separate a bevelled
/// plate from a part in its corner even when their bounding boxes overlap.
/// Each interval runs from the far side of the scene towards the camera.
Iterable<SectionPart> backToFront(
  List<SectionPart> parts,
  double dx,
  double dy,
  double dz,
) {
  _Span span(double low, double high, double direction) =>
      direction < 0 ? (-high, -low) : (low, high);

  final useDiagonals = parts.any((p) => p is Extrusion && p.footprint != null);

  _Box bounds(SectionPart part) {
    var y0 = double.infinity, z0 = double.infinity;
    var y1 = double.negativeInfinity, z1 = double.negativeInfinity;
    for (final edge in part.profile) {
      final y = part.y + part.sign * edge.y;
      final z = part.z + edge.z;
      y0 = math.min(y0, y);
      y1 = math.max(y1, y);
      z0 = math.min(z0, z);
      z1 = math.max(z1, z);
    }
    final half = part.width / 2;
    if (part is Revolution) {
      y0 = part.y - half;
      y1 = part.y + half;
    }

    _Span diagonal(double k) {
      final direction = dx + k * dy;
      if (part is Extrusion && part.footprint != null) {
        final center = part.x + k * part.y;
        var low = double.infinity, high = double.negativeInfinity;
        for (final p in part.footprint!.first) {
          final d = center + part.sign * (p.dx + k * p.dy);
          low = math.min(low, d);
          high = math.max(high, d);
        }
        return span(low, high, direction);
      }
      final a = k * y0, b = k * y1;
      return span(
        part.x - half + math.min(a, b),
        part.x + half + math.max(a, b),
        direction,
      );
    }

    return (
      part: part,
      spans: [
        span(part.x - half, part.x + half, dx),
        span(y0, y1, dy),
        span(z0, z1, dz),
        if (useDiagonals) diagonal(1),
        if (useDiagonals) diagonal(-1),
      ],
      depth: part.x * dx + (y0 + y1) * dy / 2 + (z0 + z1) * dz / 2,
    );
  }

  return _ordered(parts.map(bounds).toList());
}

Iterable<SectionPart> _ordered(List<_Box> boxes) sync* {
  if (boxes.length < 2) {
    if (boxes.isNotEmpty) yield boxes.single.part;
    return;
  }
  for (var axis = 0; axis < boxes.first.spans.length; axis++) {
    boxes.sort((a, b) => a.spans[axis].$1.compareTo(b.spans[axis].$1));
    var end = boxes.first.spans[axis].$2;
    // Prefer a balanced split when several gaps are available.
    var cut = 0;
    var imbalance = boxes.length;
    for (var i = 1; i < boxes.length; i++) {
      final (low, high) = boxes[i].spans[axis];
      final difference = (2 * i - boxes.length).abs();
      if (low >= end && difference < imbalance) {
        cut = i;
        imbalance = difference;
      }
      end = math.max(end, high);
    }
    if (cut != 0) {
      yield* _ordered(boxes.sublist(0, cut));
      yield* _ordered(boxes.sublist(cut));
      return;
    }
  }

  // With no separating plane, centre depth is only an approximation.
  boxes.sort((a, b) => a.depth.compareTo(b.depth));
  yield* boxes.map((box) => box.part);
}

/// A vertical face in camera coordinates. X is horizontal screen position
/// and Y is depth in the XY plane, before applying camera elevation.
typedef PlateWall = ({Offset a, Offset b, Color color});

/// Order the walls of plates sharing one Z interval. A frame can have
/// walls both behind and in front of another part in the same layer.
List<PlateWall> plateWalls(List<Extrusion> plates, double c, double s) {
  final walls = <PlateWall>[];
  for (final plate in plates) {
    Offset rotate(Offset p) {
      final x = plate.x + plate.sign * p.dx;
      final y = plate.y + plate.sign * p.dy;
      return Offset(x * c + y * s, x * s - y * c);
    }

    for (final ring in plate.footprint!) {
      var a = rotate(ring.last);
      for (final p in ring) {
        final b = rotate(p);
        // Outer and inner contours wind in opposite directions.
        if (b.dx > a.dx) walls.add((a: a, b: b, color: plate.endColor));
        a = b;
      }
    }
  }
  if (plates.length == 1) return walls;

  double depth(PlateWall w, double x) =>
      w.a.dy + (w.b.dy - w.a.dy) * ((x - w.a.dx) / (w.b.dx - w.a.dx));

  // Sweep from left to right. All earlier segments overlapping a new
  // segment span its left endpoint. Nonintersecting edges keep the same
  // depth order over their shared interval, so one comparison suffices.
  walls.sort((u, v) => u.a.dx.compareTo(v.a.dx));
  final ordered = <PlateWall>[];
  for (final w in walls) {
    var index = 0;
    for (final other in ordered) {
      if (other.b.dx > w.a.dx) {
        final x = (w.a.dx + math.min(w.b.dx, other.b.dx)) / 2;
        if (depth(other, x) > depth(w, x)) break;
      }
      index++;
    }
    ordered.insert(index, w);
  }
  return ordered;
}
