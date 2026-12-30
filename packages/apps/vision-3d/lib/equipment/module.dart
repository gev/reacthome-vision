import 'dart:ui';

import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue/module.dart';
import 'package:vision_3d/equipment/model.dart';
import 'package:vision_3d/equipment/view.dart';

final equipmentModule = nativeModule('vision.equipment', [
  (
    'edge-yz',
    _named((p) => SectionEdge(
      p.number('y'),
      p.number('z'),
      _rgb(p.properties['color']),
      _drawing(p.properties['drawing']),
      _drawing(p.properties['marking']),
      p.properties['pitch'] == null ? null : p.number('pitch'),
    )),
  ),
  ('extrude-x', _named(_extrude)),
  (
    'place-part',
    _named((p) {
      final flag = p.properties['reverse'];
      final turn = flag == null ? false : toBool(flag);
      if (turn == null) throw const FormatException('Expected boolean :reverse');
      final x = p.number('x', 0);
      final y = p.number('y', 0);
      final z = p.number('z', 0);
      return Equipment(p.solid.parts.map((part) => part.place(x, y, z, turn)));
    }),
  ),
  (
    'assemble-parts',
    IrSpecial((args) => sequenceAll(args.map(eval).toList()).bind((values) {
      final parts = <EquipmentPart>[];
      for (final item in values) {
        final solid = to<Equipment>(item);
        if (solid == null) {
          return throwError(wrongArgumentType(['Expected equipment solid']));
        }
        parts.addAll(solid.parts);
      }
      if (parts.isEmpty) return throwError(wrongArgumentType(['Empty assembly']));
      return Eval.pure(IrNativeValue(Value(Equipment(parts))));
    })),
  ),
  ('equipment-view', _named((p) => EquipmentView(model: p.solid))),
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

  Equipment get solid => to<Equipment>(properties['solid']) ??
      (throw const FormatException('Expected equipment :solid'));
}

Equipment _extrude(IrObject p) {
  final width = p.number('width');
  final profile = p.properties['profile'];
  if (width <= 0 || profile is! IrList || profile.elements.length < 3) {
    throw const FormatException('Expected positive width and a YZ profile');
  }
  final edges = profile.elements.map((item) {
    final edge = to<SectionEdge>(item);
    if (edge == null) throw const FormatException('Expected edge-yz');
    final d = edge.pitch;
    if (d != null) {
      final n = width / d;
      if (!n.isFinite || n < 1 || n > 10000 || (n - n.round()).abs() > 1e-7) {
        throw const FormatException('Pitch must divide the width');
      }
    }
    return edge;
  }).toList();
  var area = 0.0;
  for (var i = 0; i < edges.length; i++) {
    final a = edges[i], b = edges[(i + 1) % edges.length];
    if (a.y == b.y && a.z == b.z) {
      throw const FormatException('Zero-length profile edge');
    }
    area += a.y * b.z - b.y * a.z;
  }
  if (area <= 0) throw const FormatException('Expected a CCW profile');
  return Equipment([EquipmentPart(width, _rgb(p.properties['color']), edges)]);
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
