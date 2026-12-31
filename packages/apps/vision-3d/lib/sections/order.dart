import 'dart:math' as math;

import 'package:vision_3d/sections/model.dart';

typedef _Span = (double, double);
typedef _Box = ({SectionPart part, List<_Span> spans, double depth});

/// Order disjoint groups using planes perpendicular to X, Y or Z. Each
/// interval is oriented from the far side of the scene towards the camera.
Iterable<SectionPart> backToFront(
  List<SectionPart> parts,
  double dx,
  double dy,
  double dz,
) {
  _Span span(double low, double high, double direction) =>
      direction < 0 ? (-high, -low) : (low, high);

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
    return (
      part: part,
      spans: [
        span(part.x - half, part.x + half, dx),
        span(y0, y1, dy),
        span(z0, z1, dz),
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
  for (var axis = 0; axis < 3; axis++) {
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
