import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui show Gradient;

import 'package:flutter/widgets.dart';
import 'package:vision_3d/sections/model.dart';
import 'package:vision_3d/sections/order.dart';

/// Orthographic projection of extruded and revolved profiles.
final class SectionPainter extends CustomPainter {
  SectionPainter(this.model, this.yaw, this.elevation, this.zoom);

  final SectionScene model;
  final double yaw, elevation, zoom;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || model.parts.isEmpty) return;
    final c = math.cos(yaw), s = math.sin(yaw);
    final v = math.sin(elevation), h = math.cos(elevation);
    final dx = s * h, dy = -c * h;
    Offset project(SectionPart part, double u, SectionEdge edge) {
      final x = part.x + u * part.sign;
      final y = part.y + edge.y * part.sign;
      return Offset(x * c + y * s, (x * s - y * c) * v - (part.z + edge.z) * h);
    }

    Offset axis(Revolution part, double z) => Offset(
      part.x * c + part.y * s,
      (part.x * s - part.y * c) * v - (part.z + z) * h,
    );

    Rect? bounds;
    for (final part in model.parts) {
      for (final edge in part.profile) {
        final span = switch (part) {
          Revolution ring => Rect.fromCenter(
            center: axis(ring, edge.z),
            width: edge.y * 2,
            height: edge.y * 2 * v.abs(),
          ),
          Extrusion() => Rect.fromPoints(
            project(part, -part.width / 2, edge),
            project(part, part.width / 2, edge),
          ),
        };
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

    void drawParts(List<SectionPart> group) {
      final parts = backToFront(group, dx, dy, v).toList();
      final paint = Paint();
      for (var index = 0; index < parts.length; index++) {
        final part = parts[index];
        if (part is Revolution) {
          canvas.save();
          final center = axis(part, 0);
          canvas.translate(center.dx, center.dy);
          _paintRevolution(canvas, part, paint, c, s, h, v);
          canvas.restore();
          continue;
        }
        if (part is! Extrusion) continue;
        if (part.footprint != null) {
          final layer = [part];
          while (index + 1 < parts.length) {
            final next = parts[index + 1];
            if (next is! Extrusion || next.footprint == null ||
                next.z != part.z || next.profile[2].z != part.profile[2].z) {
              break;
            }
            layer.add(next);
            index++;
          }
          _paintPlates(canvas, layer, paint, c, s, h, v);
          continue;
        }
        final edges = part.profile;
        final radius = part.radiusZ;
        if (radius > 0) {
          _paintRim(canvas, part, paint, c, s, h, v);
        }
        final half = part.width / 2;
        final side = dy * part.sign;
        final visible = <(double, double, SectionEdge, SectionEdge)>[];
        for (var i = 0; i < edges.length; i++) {
          final a = edges[i], b = edges[(i + 1) % edges.length];
          final facing = side * (b.z - a.z) - v * (b.y - a.y);
          if (facing <= 1e-8) continue;
          final depth = side * (a.y + b.y) + v * (a.z + b.z);
          visible.add((depth, facing, a, b));
        }
        visible.sort((a, b) => a.$1.compareTo(b.$1));
        for (final (_, facing, a, b) in visible) {
          final start = project(part, -half, a);
          final right = project(part, half, a);
          final bottom = project(part, -half, b);
          final length = Offset(b.y - a.y, b.z - a.z).distance;
          final horizontal = (right - start) / part.width;
          final vertical = (bottom - start) / length;
          canvas.save();
          final matrix = Float64List.fromList([
            horizontal.dx, horizontal.dy, 0, 0,
            vertical.dx, vertical.dy, 0, 0,
            0, 0, 1, 0,
            start.dx, start.dy, 0, 1,
          ]);
          canvas.transform(matrix);
          final face = Rect.fromLTWH(0, 0, part.width, length);
          final decorated = a.image != null || a.drawing.isNotEmpty ||
              a.marking.isNotEmpty || a.reflection.isNotEmpty;
          final capMask = a.z == b.z ? part.openings : null;
          final holes = capMask == null || a.y > b.y
              ? capMask
              : capMask.transform(Float64List.fromList([
                  1, 0, 0, 0,
                  0, -1, 0, 0,
                  0, 0, 1, 0,
                  0, length, 0, 1,
                ]));
          if (holes != null) {
            canvas.clipPath(Path()
              ..fillType = PathFillType.evenOdd
              ..addRect(face)
              ..addPath(holes, Offset.zero));
          }
          paint.color = a.color;
          if (radius > 0 && a.z == b.z) {
            final cap = RRect.fromRectAndRadius(face, Radius.circular(radius));
            canvas.drawRRect(cap, paint);
            if (decorated) canvas.clipRRect(cap);
          } else {
            final wall = Rect.fromLTRB(radius, 0, part.width - radius, length);
            canvas.drawRect(wall, paint);
            if (decorated) canvas.clipRect(wall);
          }
          if (decorated) {
            a.image?.draw(canvas, part.width, length);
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
            for (final (color, path) in a.marking) {
              canvas.drawPath(path, paint..color = color);
            }
            if (a.reflection.isNotEmpty) {
              // Project the view direction onto the two local face axes.
              // At normal incidence the reflection matches the flat preview.
              final u = dx * part.sign;
              final w = (side * (b.y - a.y) + v * (b.z - a.z)) / length;
              final grazing = 1.0 - math.min(1.0, facing / length);
              canvas.translate(-u * face.width * 0.45, -w * face.height * 0.35);
              for (final (color, path) in a.reflection) {
                final alpha = math.min(1.0, color.a * (1 + 1.8 * grazing * grazing));
                canvas.drawPath(path, paint..color = color.withValues(alpha: alpha));
              }
            }
          }
          canvas.restore();
          if (holes != null) {
            // Project both ends of a through opening. Only rays crossing
            // both caps can see past the shell and its contents.
            final near = holes.transform(matrix);
            final rise = h * (edges[2].z - edges[0].z);
            final far = near.shift(Offset(0, v > 0 ? rise : -rise));
            canvas.save();
            canvas.clipPath(near);
            canvas.drawPath(
              Path.combine(PathOperation.difference, near, far),
              paint..color = part.endColor,
            );
            drawParts(part.contents);
            canvas.restore();
          }
        }
        if (radius == 0 && dx.abs() > 1e-8) {
          final end = dx * part.sign > 0 ? half : -half;
          final cap = Path()..addPolygon(
            edges.map((edge) => project(part, end, edge)).toList(),
            true,
          );
          canvas.drawPath(cap, paint..color = part.endColor);
        }
      }
    }

    drawParts(model.parts);
    canvas.restore();
  }

  void _paintPlates(
    Canvas canvas,
    List<Extrusion> layer,
    Paint paint,
    double c,
    double s,
    double h,
    double v,
  ) {
    final base = layer.first.z * h;
    final rise = Offset(0, -h * layer.first.profile[2].z);
    Offset project(Offset p) => Offset(p.dx, p.dy * v - base);

    final path = Path();
    Color? color;
    for (final wall in plateWalls(layer, c, s)) {
      if (color != null && color != wall.color) {
        canvas.drawPath(path, paint..color = color);
        path.reset();
      }
      color = wall.color;
      final a = project(wall.a), b = project(wall.b);
      path.addPolygon([a, b, b + rise, a + rise], true);
    }
    if (color != null) canvas.drawPath(path, paint..color = color);

    // Every visible cap in this layer is in front of all its walls.
    if (v.abs() < 1e-8) return;
    for (final plate in layer) {
      _paintPlateCap(canvas, plate, paint, c, s, h, v);
    }
  }

  void _paintPlateCap(
    Canvas canvas,
    Extrusion part,
    Paint paint,
    double c,
    double s,
    double h,
    double v,
  ) {
    final top = part.profile[2];
    final face = v > 0 ? top : part.profile.first;
    final sign = part.sign;
    final x = part.x - sign * part.width / 2;
    final y = part.y + sign * top.y;
    final start = Offset(
      x * c + y * s,
      (x * s - y * c) * v - (part.z + face.z) * h,
    );
    canvas.save();
    canvas.transform(Float64List.fromList([
      sign * c, sign * s * v, 0, 0,
      -sign * s, sign * c * v, 0, 0,
      0, 0, 1, 0,
      start.dx, start.dy, 0, 1,
    ]));
    final cap = part.capPath();
    canvas.drawPath(cap, paint..color = face.color);
    if (face.marking.isNotEmpty) {
      canvas.clipPath(cap);
      if (v < 0) {
        // The underside measures V from the minimum Y edge, like extrude-x.
        canvas.translate(0, top.y - face.y);
        canvas.scale(1, -1);
      }
      for (final (color, path) in face.marking) {
        canvas.drawPath(path, paint..color = color);
      }
    }
    canvas.restore();
  }

  // The visible side of a rounded rectangle runs between the two
  // horizontal tangents in screen space. Project the same arcs as GLB.
  void _paintRim(
    Canvas canvas,
    Extrusion part,
    Paint paint,
    double c,
    double s,
    double h,
    double v,
  ) {
    final [a, b, top, _] = part.profile;
    final r = part.radiusZ;
    final x = part.width / 2 - r;
    final rise = Offset(0, -h * (top.z - a.z));
    final perimeter = <Offset>[];
    void arc(double cx, double cy, int start) {
      for (var i = 0; i <= 8; i++) {
        final angle = (start + i) * math.pi / 16;
        final px = part.x + part.sign * (cx + r * math.cos(angle));
        final py = part.y + part.sign * (cy + r * math.sin(angle));
        perimeter.add(Offset(
          px * c + py * s,
          (px * s - py * c) * v - (part.z + a.z) * h,
        ));
      }
    }

    arc(x, a.y + r, -8);
    arc(x, b.y - r, 0);
    arc(-x, b.y - r, 8);
    arc(-x, a.y + r, 16);
    final wall = Path();
    for (var i = 0; i < perimeter.length; i++) {
      final left = perimeter[i], right = perimeter[(i + 1) % perimeter.length];
      if (right.dx <= left.dx) continue;
      wall.addPolygon([left, right, right + rise, left + rise], true);
    }
    canvas.drawPath(wall, paint..color = part.endColor);
  }

  // At height z each parallel projects to an ellipse. For a tapered wall
  // the visible arc ends where its normal is perpendicular to the view.
  void _paintRevolution(
    Canvas canvas,
    Revolution part,
    Paint paint,
    double c,
    double s,
    double h,
    double v,
  ) {
    final rings = part.profile;
    Rect ellipse(SectionEdge edge) => Rect.fromCenter(
      center: Offset(0, -h * edge.z),
      width: 2 * edge.y,
      height: 2 * edge.y * v.abs(),
    );
    Offset point(SectionEdge edge, double angle) => Offset(
      edge.y * math.cos(angle),
      edge.y * math.sin(angle) * v - h * edge.z,
    );

    for (var k = 0; k < rings.length - 1; k++) {
      final i = v < 0 ? rings.length - 2 - k : k;
      final a = rings[i], b = rings[i + 1];
      final side = h * (b.z - a.z);
      final slope = v * (b.y - a.y);
      if (slope >= side) continue;
      final path = Path()..fillType = PathFillType.evenOdd;
      if (slope <= -side) {
        if (a.y > 0) path.addOval(ellipse(a));
        if (b.y > 0) path.addOval(ellipse(b));
      } else {
        final start = math.asin(slope / side);
        final sweep = math.pi - 2 * start;
        final steps = (sweep * 48 / math.pi).ceil();
        path.addPolygon([
          for (var j = 0; j <= steps; j++) point(a, start + sweep * j / steps),
          for (var j = steps; j >= 0; j--) point(b, start + sweep * j / steps),
        ], true);
      }
      paint.color = a.color;
      if (part.metallic) {
        // A broad reflection on the cap and a narrower band on the rim.
        final r = math.max(a.y, b.y);
        final cap = a.z == b.z;
        final center = Offset(0, -h * (a.z + b.z) / 2);
        final axis = cap ? Offset(0.82 * r, 0.57 * r * v.abs()) : Offset(r, 0);
        final shift = h * (0.25 * c + 0.15 * s);
        final shadow = Color.lerp(a.color, const Color(0xff151921), 0.58)!;
        final shine = Color.lerp(a.color, const Color(0xffffffff), 0.92)!;
        paint.shader = ui.Gradient.linear(
          center + axis * (shift - 1), center + axis * (shift + 1),
          [shadow, a.color, shine, a.color, shadow, a.color],
          cap ? const [0, 0.18, 0.36, 0.56, 0.86, 1]
              : const [0, 0.27, 0.35, 0.45, 0.75, 1],
        );
      }
      canvas.drawPath(path, paint);
      paint.shader = null;
      if (a.drawing.isEmpty && a.marking.isEmpty) continue;

      // Disc artwork uses the top left of its bounding square as origin.
      final radius = math.max(a.y, b.y);
      final cos = part.sign * c, sin = part.sign * s;
      canvas.save();
      canvas.clipPath(path);
      canvas.transform(Float64List.fromList([
        cos, v * sin, 0, 0,
        -sin, v * cos, 0, 0,
        0, 0, 1, 0,
        0, -h * a.z, 0, 1,
      ]));
      canvas.translate(-radius, -radius);
      for (final (color, shape) in [...a.drawing, ...a.marking]) {
        canvas.drawPath(shape, paint..color = color);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(SectionPainter old) =>
      old.model != model || old.yaw != yaw || old.elevation != elevation ||
      old.zoom != zoom;
}
