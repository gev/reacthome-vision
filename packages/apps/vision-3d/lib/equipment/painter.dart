import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:vision_3d/equipment/model.dart';

/// Orthographic projection of the closed sections. Far row, case and near row
/// occupy disjoint Y intervals. Within a row the X intervals are disjoint.
final class EquipmentPainter extends CustomPainter {
  EquipmentPainter(this.model, this.yaw, this.elevation, this.zoom, this.ink);

  final Equipment model;
  final double yaw, elevation, zoom;
  final bool ink;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || model.parts.isEmpty) return;
    final c = math.cos(yaw), s = math.sin(yaw);
    final v = math.sin(elevation), h = math.cos(elevation);
    final dx = s * h, dy = -c * h;
    Offset project(EquipmentPart part, double u, SectionEdge edge) {
      final x = part.x + u * part.sign;
      final y = part.y + edge.y * part.sign;
      return Offset(x * c + y * s, (x * s - y * c) * v - (part.z + edge.z) * h);
    }

    Rect? bounds;
    for (final part in model.parts) {
      for (final edge in part.profile) {
        final span = Rect.fromPoints(
          project(part, -part.width / 2, edge),
          project(part, part.width / 2, edge),
        );
        bounds = bounds?.expandToInclude(span) ?? span;
      }
    }
    if (bounds == null || bounds.isEmpty) return;
    final scale = zoom * 0.9 * math.min(
      size.width / bounds.width,
      size.height / bounds.height,
    );
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    canvas.translate(-bounds.center.dx, -bounds.center.dy);

    final parts = model.parts.toList()..sort((a, b) {
      final row = ((a.y - b.y) * dy).compareTo(0);
      if (row != 0 && dy.abs() > 1e-8 && a.y != b.y) return row;
      return (a.x * dx).compareTo(b.x * dx);
    });
    final paint = Paint();
    for (final part in parts) {
      final edges = part.profile;
      final half = part.width / 2;
      final side = dy * part.sign;
      final visible = <(double, SectionEdge, SectionEdge)>[];
      for (var i = 0; i < edges.length; i++) {
        final a = edges[i], b = edges[(i + 1) % edges.length];
        final facing = side * (b.z - a.z) - v * (b.y - a.y);
        if (facing <= 1e-8) continue;
        final depth = side * (a.y + b.y) + math.min(v, 0.0) * (a.z + b.z);
        visible.add((depth, a, b));
      }
      visible.sort((a, b) => a.$1.compareTo(b.$1));
      for (final (_, a, b) in visible) {
        final start = project(part, -half, a);
        final right = project(part, half, a);
        final bottom = project(part, -half, b);
        final length = Offset(b.y - a.y, b.z - a.z).distance;
        final horizontal = (right - start) / part.width;
        final vertical = (bottom - start) / length;
        canvas.save();
        canvas.transform(Float64List.fromList([
          horizontal.dx, horizontal.dy, 0, 0,
          vertical.dx, vertical.dy, 0, 0,
          0, 0, 1, 0,
          start.dx, start.dy, 0, 1,
        ]));
        final face = Rect.fromLTWH(0, 0, part.width, length);
        canvas.drawRect(face, paint..color = a.color);
        if (a.drawing.isNotEmpty || (ink && a.marking.isNotEmpty)) {
          canvas.clipRect(face);
          final step = a.pitch ?? part.width;
          final n = (part.width / step).round();
          canvas.save();
          for (var i = 0; i < n; i++) {
            for (final (color, path) in a.drawing) {
              canvas.drawPath(path, paint..color = color);
            }
            canvas.translate(step, 0);
          }
          canvas.restore();
          if (ink) {
            for (final (color, path) in a.marking) {
              canvas.drawPath(path, paint..color = color);
            }
          }
        }
        canvas.restore();
      }
      if (dx.abs() > 1e-8) {
        final end = dx * part.sign > 0 ? half : -half;
        final cap = Path()..addPolygon(
          edges.map((edge) => project(part, end, edge)).toList(),
          true,
        );
        canvas.drawPath(cap, paint..color = part.endColor);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(EquipmentPainter old) =>
      old.model != model || old.yaw != yaw || old.elevation != elevation ||
      old.zoom != zoom || old.ink != ink;
}
