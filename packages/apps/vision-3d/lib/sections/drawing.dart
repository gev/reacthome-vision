import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:vision_3d/sections/model.dart';

/// Flat vector artwork in millimetres. Origin and axes match the SVG viewBox.
final class Drawing2d {
  Drawing2d._(this.size, Drawing paths) : paths = List.unmodifiable(paths);

  final Size size;
  final Drawing paths;

  /// Same +Z projection and stable depth order as Vision.Svg.renderSvg.
  factory Drawing2d.front(SectionScene scene, {bool markings = true}) {
    Rect? bounds;
    for (final part in scene.parts) {
      for (final a in part.profile) {
        final y = -part.y - part.sign * a.y;
        final span = part is Revolution
            ? Rect.fromCircle(center: Offset(part.x, -part.y), radius: a.y)
            : Rect.fromLTWH(part.x - part.width / 2, y, part.width, 0);
        bounds = bounds?.expandToInclude(span) ?? span;
      }
    }
    if (bounds == null || bounds.isEmpty) {
      throw const FormatException('Expected a non-empty projection');
    }
    final paths = _project(scene.parts, bounds.topLeft, markings);
    return Drawing2d._(bounds.size, paths);
  }

  static Drawing _project(
    List<SectionPart> parts,
    Offset origin,
    bool markings,
  ) {
    final faces = <_Face>[];
    for (final part in parts) {
      final profile = part.profile;
      for (var i = 0; i < profile.length; i++) {
        final a = profile[i], b = profile[(i + 1) % profile.length];
        if (a.y > b.y) faces.add(_Face(part, a, b, faces.length));
      }
    }
    faces.sort((a, b) {
      final order = a.depth.compareTo(b.depth);
      return order != 0 ? order : a.index.compareTo(b.index);
    });
    final paths = <(Color, Path)>[];
    for (final face in faces) {
      face.flatten(paths, origin, markings);
    }
    return paths;
  }

  /// Draw into an arbitrary editor rectangle without changing the aspect ratio.
  void draw(Canvas canvas, Rect destination) {
    if (destination.isEmpty) return;
    final scale = math.min(
      destination.width / size.width,
      destination.height / size.height,
    );
    final origin = destination.center - size.center(Offset.zero) * scale;
    final paint = Paint();
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.scale(scale);
    canvas.clipRect(Offset.zero & size);
    for (final (color, path) in paths) {
      canvas.drawPath(path, paint..color = color);
    }
    canvas.restore();
  }
}

final class _Face {
  const _Face(this.part, this.a, this.b, this.index);

  final SectionPart part;
  final SectionEdge a, b;
  final int index;

  double get depth => part.z + (a.z + b.z) / 2;

  void flatten(Drawing paths, Offset origin, bool markings) {
    final sign = part.sign;
    if (part is Revolution) {
      final center = Offset(part.x, -part.y) - origin;
      final disc = Rect.fromCircle(center: center, radius: a.y);
      paths.add((a.color, Path()..addOval(disc)));
      if (a.drawing.isEmpty && (!markings || a.marking.isEmpty)) return;
      final corner = center - Offset(sign * a.y, sign * a.y);
      final transform = Float64List.fromList([
        sign, 0, 0, 0,
        0, sign, 0, 0,
        0, 0, 1, 0,
        corner.dx, corner.dy, 0, 1,
      ]);
      for (final (color, path) in [...a.drawing, if (markings) ...a.marking]) {
        paths.add((color, path.transform(transform)));
      }
      return;
    }
    final height = a.y - b.y;
    final x = part.x - origin.dx - sign * part.width / 2;
    final y = -part.y - origin.dy - sign * a.y;
    final rect = Rect.fromPoints(
      Offset(x, y),
      Offset(x + sign * part.width, y + sign * height),
    );
    final radius = switch (part) {
      Extrusion(:final radiusZ) => radiusZ,
      Revolution() => 0.0,
    };
    var outline = Path();
    if (radius > 0) {
      outline.addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    } else {
      outline.addRect(rect);
    }
    final box = part;
    if (box is Extrusion && box.openings != null) {
      final holes = box.openings!.transform(Float64List.fromList([
        sign, 0, 0, 0,
        0, sign, 0, 0,
        0, 0, 1, 0,
        x, y, 0, 1,
      ]));
      outline = Path.combine(PathOperation.difference, outline, holes);
      final extents = holes.getBounds();
      final inner = Drawing2d._project(box.contents, origin, markings);
      for (final (color, path) in inner) {
        if (!path.getBounds().overlaps(extents)) continue;
        final cropped = Path.combine(PathOperation.intersect, path, holes);
        if (!cropped.getBounds().isEmpty) paths.add((color, cropped));
      }
    }
    final clip = radius > 0 || (box is Extrusion && box.openings != null);
    paths.add((a.color, outline));

    final scaleY = sign * height / Offset(height, a.z - b.z).distance;
    void append(Drawing artwork, double offset) {
      if (artwork.isEmpty) return;
      final matrix = Float64List.fromList([
        sign, 0, 0, 0,
        0, scaleY, 0, 0,
        0, 0, 1, 0,
        x + sign * offset, y, 0, 1,
      ]);
      for (final (color, path) in artwork) {
        final shape = path.transform(matrix);
        final projected = clip
            ? Path.combine(PathOperation.intersect, shape, outline)
            : shape;
        paths.add((color, projected));
      }
    }

    final step = a.pitch ?? part.width;
    final count = (part.width / step).round();
    for (var i = 0; i < count; i++) {
      append(a.drawing, step * i);
    }
    if (markings) append(a.marking, 0);
  }
}

final class Drawing2dPainter extends CustomPainter {
  const Drawing2dPainter(this.drawing);

  final Drawing2d drawing;

  @override
  void paint(Canvas canvas, Size size) => drawing.draw(canvas, Offset.zero & size);

  @override
  bool shouldRepaint(Drawing2dPainter old) => drawing != old.drawing;
}
