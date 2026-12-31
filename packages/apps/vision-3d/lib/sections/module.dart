import 'dart:ui';

import 'package:flutter/widgets.dart' show CustomPaint;
import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue/module.dart';
import 'package:vision_3d/sections/drawing.dart';
import 'package:vision_3d/sections/model.dart';

final sectionModule = nativeModule('vision.sections', [
  (
    'edge-yz',
    _named((p) => SectionEdge(
      p.number('y'),
      p.number('z'),
      _rgb(p.properties['color']),
      _drawing(p.properties['drawing']),
      _drawing(p.properties['marking']),
      p.properties['pitch'] == null ? null : p.number('pitch'),
      _faceImage(p),
    )),
  ),
  ('extrude-x', _named(_extrude)),
  ('revolve-z', _named(_revolve)),
  (
    'place-part',
    _named((p) {
      final flag = p.properties['reverse'];
      final turn = flag == null ? false : toBool(flag);
      if (turn == null) throw const FormatException('Expected boolean :reverse');
      final x = p.number('x', 0);
      final y = p.number('y', 0);
      final z = p.number('z', 0);
      return SectionScene(p.solid.parts.map((part) => part.place(x, y, z, turn)));
    }),
  ),
  (
    'assemble-parts',
    IrSpecial((args) => sequenceAll(args.map(eval).toList()).bind((values) {
      final parts = <SectionPart>[];
      for (final item in values) {
        final solid = to<SectionScene>(item);
        if (solid == null) {
          return throwError(wrongArgumentType(['Expected a solid']));
        }
        parts.addAll(solid.parts);
      }
      if (parts.isEmpty) return throwError(wrongArgumentType(['Empty assembly']));
      return Eval.pure(IrNativeValue(Value(SectionScene(parts))));
    })),
  ),
]);

final drawingModule = nativeModule('vision.drawing', [
  (
    'drawing-2d',
    _named((p) {
      final drawing = Drawing2d.front(p.solid);
      return CustomPaint(
        size: drawing.size,
        painter: Drawing2dPainter(drawing),
      );
    }),
  ),
]);

Ir _named(Object Function(IrObject) build) => IrNativeFunc((arg) {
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
  double number(String key, [double? fallback]) {
    final arg = properties[key];
    final value = arg == null ? fallback : toDouble(arg);
    if (value == null || !value.isFinite) {
      throw FormatException('Expected a finite number for :$key');
    }
    return value;
  }

  SectionScene get solid => to<SectionScene>(properties['solid']) ??
      (throw const FormatException('Expected a scene in :solid'));
}

FaceImage? _faceImage(IrObject p) {
  final asset = p.properties['image'];
  final inset = p.properties['inset'];
  if (asset == null && inset == null) return null;
  final image = to<Image>(asset);
  if (image == null) throw const FormatException('Expected a texture-asset');
  if (inset == null) return FaceImage(image, 0, 0, 0, 0);
  if (inset is! IrList || inset.elements.length != 4) {
    throw const FormatException('Expected four image insets');
  }
  final sides = inset.elements.map((item) {
    final value = toDouble(item);
    if (value == null || !value.isFinite || value < 0) {
      throw const FormatException('Expected non-negative image insets');
    }
    return value;
  }).toList();
  return FaceImage(image, sides[0], sides[1], sides[2], sides[3]);
}

List<SectionEdge> _profile(IrObject p) {
  final profile = p.properties['profile'];
  if (profile is! IrList || profile.elements.length < 3) {
    throw const FormatException('Expected a YZ profile');
  }
  return profile.elements.map((item) {
    final edge = to<SectionEdge>(item);
    if (edge == null) throw const FormatException('Expected edge-yz');
    return edge;
  }).toList();
}

SectionScene _revolve(IrObject p) {
  final edges = _profile(p);
  final start = edges.first, rim = edges.last;
  if (start.y != 0 || start.z != edges[1].z || start.z >= rim.z ||
      edges.skip(1).any((edge) => edge.y <= 0)) {
    throw const FormatException('Expected a rear centre, rim and positive radii');
  }
  edges.add(SectionEdge(0, rim.z, rim.color, const [], const [], null));
  var radius = 0.0;
  for (var i = 0; i + 1 < edges.length; i++) {
    final a = edges[i], b = edges[i + 1];
    if (a.z > b.z || (a.z == b.z && a.y == b.y)) {
      throw const FormatException('Expected distinct rings in increasing Z order');
    }
    if (i > 0 && a.z == b.z) {
      final prev = edges[i - 1];
      if (prev.z == a.z && (a.y - prev.y) * (b.y - a.y) < 0) {
        throw const FormatException('Overlapping radial edges');
      }
    }
    if (a.image != null) {
      throw const FormatException('Images require an extrusion');
    }
    if (a.pitch != null) {
      throw const FormatException('Pitch requires an extrusion');
    }
    if (a.y > 0 && b.y > 0 && (a.drawing.isNotEmpty || a.marking.isNotEmpty)) {
      throw const FormatException('Only end discs accept artwork');
    }
    if (a.y > radius) radius = a.y;
  }
  return SectionScene([Revolution(radius * 2, List.unmodifiable(edges))]);
}

SectionScene _extrude(IrObject p) {
  final width = p.number('width');
  if (width <= 0) throw const FormatException('Expected positive width');
  final edges = _profile(p);
  for (final edge in edges) {
    final d = edge.pitch;
    if (d != null) {
      final n = width / d;
      if (!n.isFinite || n < 1 || n > 10000 || (n - n.round()).abs() > 1e-7) {
        throw const FormatException('Pitch must divide the width');
      }
    }
  }
  var area = 0.0;
  for (var i = 0; i < edges.length; i++) {
    final a = edges[i], b = edges[(i + 1) % edges.length];
    if (a.y == b.y && a.z == b.z) {
      throw const FormatException('Zero-length profile edge');
    }
    a.image?.destination(width, Offset(a.y - b.y, a.z - b.z).distance);
    area += a.y * b.z - b.y * a.z;
  }
  if (area <= 0) throw const FormatException('Expected a CCW profile');
  final radius = p.number('radius-z', 0);
  final holes = p.properties['openings-z'];
  final interior = p.properties['inside'];
  Path? openings;
  List<SectionPart> inside = const [];
  if (radius != 0 || holes != null || interior != null) {
    if (edges.length != 4) {
      throw const FormatException('Expected a rectangular profile');
    }
    final [a, b, c, d] = edges;
    if (a.y != d.y || b.y != c.y || a.z != b.z || c.z != d.z || c.z <= a.z ||
        radius < 0 || 2 * radius >= width || 2 * radius >= b.y - a.y) {
      throw const FormatException(
        'Expected a rectangle from the lower left and a fitting :radius-z',
      );
    }
    if (holes != null || interior != null) {
      final child = to<SectionScene>(interior);
      if (holes is! IrList || holes.elements.isEmpty ||
          child == null || child.parts.isEmpty) {
        throw const FormatException('Expected :openings-z and :inside together');
      }
      final region = RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, width, b.y - a.y),
        Radius.circular(radius),
      );
      bool fits(Offset pt) =>
          pt.dx > 0 && pt.dy > 0 && region.contains(pt);
      final mask = Path()..fillType = PathFillType.evenOdd;
      for (final ring in holes.elements) {
        if (ring is! IrList || ring.elements.length < 3) {
          throw const FormatException('Expected polygon contours in :openings-z');
        }
        final points = ring.elements.map(_point).toList();
        if (!points.every(fits)) {
          throw const FormatException('Opening outside the cap');
        }
        mask.addPolygon(points, true);
      }
      openings = mask;
      inside = child.parts;
      for (final part in inside) {
        final center = Offset(part.x + width / 2, b.y - part.y);
        for (final edge in part.profile) {
          final z = part.z + edge.z;
          final points = switch (part) {
            Revolution() => [
              Offset(edge.y, 0), Offset(-edge.y, 0),
              Offset(0, edge.y), Offset(0, -edge.y),
            ],
            Extrusion() => [
              Offset(-part.width / 2, -part.sign * edge.y),
              Offset(part.width / 2, -part.sign * edge.y),
            ],
          };
          if (z <= a.z || z >= c.z ||
              !points.every((point) => fits(center + point))) {
            throw const FormatException('Expected :inside within the box');
          }
        }
      }
    }
  }
  return SectionScene([
    Extrusion(
      width, _rgb(p.properties['color']), edges,
      radiusZ: radius, openings: openings, inside: inside,
    ),
  ]);
}

Color _rgb(Ir? value) {
  if (value is! IrString || !RegExp(r'^#[a-fA-F0-9]{6}$').hasMatch(value.value)) {
    throw const FormatException('Expected #RRGGBB');
  }
  return Color(0xff000000 | int.parse(value.value.substring(1), radix: 16));
}

Offset _point(Ir? value) {
  if (value is IrList && value.elements.length == 2) {
    final x = toDouble(value.elements[0]);
    final y = toDouble(value.elements[1]);
    if (x != null && x.isFinite && y != null && y.isFinite) {
      return Offset(x, y);
    }
  }
  throw const FormatException('Expected a pair of finite coordinates');
}

void _addContour(Path path, Ir value) {
  if (value is! IrList || value.elements.length < 3) {
    throw const FormatException('Expected a contour with at least three points');
  }
  path.addPolygon(value.elements.map(_point).toList(), true);
}

Path _figure(Ir value) {
  final path = Path()..fillType = PathFillType.evenOdd;
  if (value is IrObject) {
    final center = _point(value.properties['center']);
    final radius = value.number('radius');
    if (radius <= 0) throw const FormatException('Expected a positive radius');
    return path..addOval(Rect.fromCircle(center: center, radius: radius));
  }
  if (value is! IrList || value.elements.isEmpty) {
    throw const FormatException('Expected a contour, compound contours or a circle');
  }
  final first = value.elements.first;
  if (first is IrList && first.elements.isNotEmpty && first.elements.first is IrList) {
    for (final ring in value.elements) {
      _addContour(path, ring);
    }
  } else {
    _addContour(path, value);
  }
  return path;
}

Drawing _drawing(Ir? value) {
  if (value == null) return const [];
  if (value is! IrList) throw const FormatException('Expected a drawing');
  return value.elements.map((entry) {
    if (entry is! IrList || entry.elements.length != 2) {
      throw const FormatException('Expected a color and a figure');
    }
    return (_rgb(entry.elements.first), _figure(entry.elements[1]));
  }).toList();
}
