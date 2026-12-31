import 'dart:math' as math;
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
      _faceMaterial(p),
      _relief(p.properties['relief']),
    )),
  ),
  ('extrude-x', _named(_extrude)),
  ('extrude-z', _named(_extrudeZ)),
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

FaceMaterial _faceMaterial(IrObject p, [
  String key = 'material',
  FaceMaterial fallback = FaceMaterial.matte,
]) => switch (p.properties[key]) {
  null => fallback,
  IrString(value: 'matte') => FaceMaterial.matte,
  IrString(value: 'glass') => FaceMaterial.glass,
  IrString(value: 'anodized-aluminum') => FaceMaterial.anodizedAluminum,
  IrString(value: 'aluminum') => FaceMaterial.aluminum,
  IrString(value: 'plastic') => FaceMaterial.plastic,
  IrString(value: 'copper') => FaceMaterial.copper,
  IrString(value: 'steel') => FaceMaterial.steel,
  _ => throw FormatException('Unknown material for :$key'),
};

SectionScene _revolve(IrObject p) {
  final edges = _profile(p);
  if (edges.any((e) => e.relief.isNotEmpty)) {
    throw const FormatException('Relief requires a planar face');
  }
  final start = edges.first, rim = edges.last;
  if (start.y != 0 || start.z != edges[1].z || start.z >= rim.z ||
      edges.skip(1).any((edge) => edge.y <= 0)) {
    throw const FormatException('Expected a rear centre, rim and positive radii');
  }
  edges.add(SectionEdge(0, rim.z, rim.color, const [], const [], null, null, rim.material));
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
  final flag = p.properties['metallic'];
  final metal = flag == null ? false : toBool(flag);
  if (metal == null) throw const FormatException('Expected boolean :metallic');
  if (metal && edges.any((e) => e.material != FaceMaterial.matte)) {
    throw const FormatException('Specify either edge materials or :metallic');
  }
  return SectionScene([
    Revolution(radius * 2, List.unmodifiable(edges), metallic: metal),
  ]);
}

List<Offset> _boundary(Ir? value, {required bool outer}) {
  final List<Offset> points;
  if (value is IrObject) {
    final center = _point(value.properties['center']);
    final radius = value.number('radius');
    if (radius <= 0) throw const FormatException('Expected a positive radius');
    points = [
      for (var i = 0; i < 24; i++)
        center + Offset.fromDirection(i * math.pi / 12, radius),
    ];
  } else if (value is IrList && value.elements.length >= 3) {
    points = value.elements.map(_point).toList();
  } else {
    throw const FormatException('Expected a circle or a single contour');
  }
  var area = 0.0;
  for (var i = 0; i < points.length; i++) {
    final a = points[i], b = points[(i + 1) % points.length];
    if (a == b) throw const FormatException('Zero-length contour edge');
    area += a.dx * b.dy - a.dy * b.dx;
  }
  if (area == 0) throw const FormatException('Empty contour');
  return (area > 0) == outer ? points : points.reversed.toList();
}

// Endpoints alone cannot detect an edge crossing a concavity or a bore.
void _validateLoops(List<List<Offset>> loops) {
  final points = <Offset>{};
  final edges = <(Offset, Offset)>[];
  double turn(Offset a, Offset b, Offset c) =>
      (b.dx - a.dx) * (c.dy - a.dy) - (b.dy - a.dy) * (c.dx - a.dx);
  bool between(Offset a, Offset b, Offset p) =>
      (p.dx - a.dx) * (p.dx - b.dx) <= 0 &&
      (p.dy - a.dy) * (p.dy - b.dy) <= 0;
  bool straddles(Offset a, Offset b, Offset c, Offset d) {
    final p = turn(a, b, c), q = turn(a, b, d);
    return p * q < 0 ||
        (p == 0 && between(a, b, c)) ||
        (q == 0 && between(a, b, d));
  }

  for (final ring in loops) {
    var a = ring.last;
    for (final b in ring) {
      if (!points.add(b)) throw const FormatException('Repeated vertex');
      for (final (c, d) in edges) {
        if (a == d || b == c) continue;
        if (straddles(a, b, c, d) && straddles(c, d, a, b)) {
          throw const FormatException('Expected simple, disjoint contours');
        }
      }
      edges.add((a, b));
      a = b;
    }
  }
}

List<FaceRelief> _relief(Ir? value) {
  if (value == null) return const [];
  if (value is! IrList) {
    throw const FormatException('Expected a list of relief contours');
  }
  return value.elements.map((item) {
    if (item is! IrObject) throw const FormatException('Expected a relief contour');
    final ring = _boundary(item.properties['outline'], outer: true);
    final depth = item.number('depth');
    if (depth < 0) throw const FormatException('Negative relief depth');
    final color = _rgb(item.properties['color']);
    final wall = _rgb(item.properties['wall'] ?? item.properties['color']);
    final flag = item.properties['metallic'];
    final metal = flag == null ? false : toBool(flag);
    if (metal == null) throw const FormatException('Expected boolean :metallic');
    if (flag != null && item.properties.containsKey('material')) {
      throw const FormatException('Specify either :material or :metallic');
    }
    final material = metal ? FaceMaterial.metal : _faceMaterial(item);
    final wallMaterial = _faceMaterial(item, 'wall-material', material);
    final children = _relief(item.properties['relief']);
    _checkRelief(ring, children);
    return FaceRelief(ring, depth, color, wall, material, wallMaterial, children);
  }).toList();
}

void _checkRelief(List<Offset> rim, List<FaceRelief> children) {
  _validateLoops([rim, for (final child in children) child.ring]);
  if (children.isEmpty) return;
  final parent = Path()..addPolygon(rim, true);
  final paths = [for (final child in children) Path()..addPolygon(child.ring, true)];
  for (var i = 0; i < children.length; i++) {
    final point = children[i].ring.first;
    if (!parent.contains(point) ||
        paths.any((p) => p != paths[i] && p.contains(point))) {
      throw const FormatException('Each relief contour must fit its parent');
    }
  }
}

SectionScene _extrudeZ(IrObject p) {
  final h = p.number('height');
  if (h <= 0) throw const FormatException('Expected positive height');
  final side = _rgb(p.properties['color']);
  final top = _rgb(p.properties['top'] ?? p.properties['color']);
  final bottom = _rgb(p.properties['bottom'] ?? p.properties['color']);
  final outer = _boundary(p.properties['outline'], outer: true);
  final holes = p.properties['holes'];
  if (holes != null && holes is! IrList) {
    throw const FormatException('Expected a list of holes');
  }
  final perimeter = Path()..addPolygon(outer, true);
  final loops = [outer];
  final windows = <Path>[];
  if (holes is IrList) {
    for (final item in holes.elements) {
      final ring = _boundary(item, outer: false);
      final window = Path()..addPolygon(ring, true);
      if (!ring.every(perimeter.contains) ||
          windows.any((other) => other.contains(ring.first)) ||
          loops.skip(1).any((other) => window.contains(other.first))) {
        throw const FormatException('Expected separate holes inside the outline');
      }
      windows.add(window);
      loops.add(ring);
    }
  }
  _validateLoops(loops);
  // Path stores single-precision coordinates. Keep the model bounds in
  // doubles so touching plates and adjacent X extrusions share a plane.
  var bounds = Rect.fromPoints(outer.first, outer.first);
  for (final p in outer.skip(1)) {
    bounds = bounds.expandToInclude(Rect.fromPoints(p, p));
  }
  final cx = bounds.center.dx;
  final material = _faceMaterial(p);
  final topMaterial = _faceMaterial(p, 'top-material', material);
  SectionEdge edge(double y, double z, Color color, [Drawing ink = const []]) =>
      SectionEdge(y, z, color, const [], ink, null, null, material);
  final edges = [
    edge(bounds.top, 0, bottom, _drawing(p.properties['bottom-marking'])),
    edge(bounds.bottom, 0, side),
    SectionEdge(
      bounds.bottom, h, top, const [], _drawing(p.properties['marking']), null,
      null, topMaterial,
    ),
    edge(bounds.top, h, side),
  ];
  return SectionScene([
    Extrusion(
      bounds.width, side, edges, x: cx,
      footprint: [
        for (final ring in loops) [
          for (final pt in ring) Offset(pt.dx - cx, pt.dy),
        ],
      ],
    ),
  ]);
}

SectionScene _extrude(IrObject p) {
  final width = p.number('width');
  if (width <= 0) throw const FormatException('Expected positive width');
  final edges = _profile(p);
  final radius = p.number('radius-z', 0);
  final holes = p.properties['openings-z'];
  final interior = p.properties['inside'];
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
    final length = Offset(a.y - b.y, a.z - b.z).distance;
    a.image?.destination(width, length);
    if (a.relief.isNotEmpty) {
      if ((radius != 0 || holes != null || interior != null) && a.y != b.y) {
        throw const FormatException('Box relief requires a vertical side');
      }
      final right = (a.pitch ?? width) - radius;
      _checkRelief([
        Offset(radius, 0), Offset(right, 0),
        Offset(right, length), Offset(radius, length),
      ], a.relief);
    }
    area += a.y * b.z - b.y * a.z;
  }
  if (area <= 0) throw const FormatException('Expected a CCW profile');
  final openings = <List<Offset>>[];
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
      for (final ring in holes.elements) {
        if (ring is! IrList || ring.elements.length < 3) {
          throw const FormatException('Expected polygon contours in :openings-z');
        }
        final points = ring.elements.map(_point).toList();
        if (!points.every(fits)) {
          throw const FormatException('Opening outside the cap');
        }
        openings.add(points);
      }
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
      endMaterial: _faceMaterial(p, 'end-material'),
      radiusZ: radius, openingLoops: openings, inside: inside,
    ),
  ]);
}

Color _rgb(Ir? value) {
  if (value is! IrString || !RegExp(r'^#[a-fA-F0-9]{6}$').hasMatch(value.value)) {
    throw const FormatException('Expected #RRGGBB');
  }
  return Color(0xff000000 | int.parse(value.value.substring(1), radix: 16));
}

Color _ink(Ir value) {
  if (value is IrString && RegExp(r'^#[a-fA-F0-9]{8}$').hasMatch(value.value)) {
    final rgba = int.parse(value.value.substring(1), radix: 16);
    return Color(((rgba & 0xff) << 24) | (rgba >>> 8));
  }
  return _rgb(value);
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
    return (_ink(entry.elements.first), _figure(entry.elements[1]));
  }).toList();
}
