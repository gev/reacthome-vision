import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:vision_3d/sections/model.dart';

/// Images follow their projected face in the same depth order as vector paths.
final class _Photo {
  const _Photo(this.image, this.matrix, this.width, this.height);

  final FaceImage image;
  final Float64List matrix;
  final double width, height;

  void draw(Canvas canvas, Path clip) {
    canvas.save();
    canvas.clipPath(clip);
    canvas.transform(matrix);
    image.draw(canvas, width, height);
    canvas.restore();
  }
}

/// Flat artwork in millimetres. Origin and axes match the SVG viewBox.
final class Drawing2d {
  Drawing2d._(this.size, Drawing paths, this._photos)
      : paths = List.unmodifiable(paths);

  final Map<Path, _Photo> _photos;
  int get imageCount => _photos.length;

  final Size size;
  final Drawing paths;

  /// Same +Z projection and stable depth order as Vision.Svg.renderSvg.
  factory Drawing2d.front(SectionScene scene) {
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
    final photos = <Path, _Photo>{};
    final paths = _project(scene.parts, bounds.topLeft, photos);
    return Drawing2d._(bounds.size, paths, photos);
  }

  static Drawing _project(
    List<SectionPart> parts,
    Offset origin,
    Map<Path, _Photo> photos,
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
      face.flatten(paths, origin, photos);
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
      _photos[path]?.draw(canvas, path);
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

  void flatten(
    Drawing paths,
    Offset origin,
    Map<Path, _Photo> photos,
  ) {
    final sign = part.sign;
    if (part is Revolution) {
      final center = Offset(part.x, -part.y) - origin;
      final disc = Rect.fromCircle(center: center, radius: a.y);
      paths.add((a.color, Path()..addOval(disc)));
      if (a.drawing.isEmpty && a.marking.isEmpty) return;
      final corner = center - Offset(sign * a.y, sign * a.y);
      final transform = Float64List.fromList([
        sign, 0, 0, 0,
        0, sign, 0, 0,
        0, 0, 1, 0,
        corner.dx, corner.dy, 0, 1,
      ]);
      for (final (color, path) in [...a.drawing, ...a.marking]) {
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
    final box = part;
    var outline = Path();
    if (box is Extrusion && box.footprint != null) {
      outline = box.capPath().transform(Float64List.fromList([
        sign, 0, 0, 0,
        0, sign, 0, 0,
        0, 0, 1, 0,
        x, y, 0, 1,
      ]));
    } else if (radius > 0) {
      outline.addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    } else {
      outline.addRect(rect);
    }
    final apertures = box is Extrusion ? box.openings : null;
    if (box is Extrusion && apertures != null) {
      final holes = apertures.transform(Float64List.fromList([
        sign, 0, 0, 0,
        0, sign, 0, 0,
        0, 0, 1, 0,
        x, y, 0, 1,
      ]));
      outline = Path.combine(PathOperation.difference, outline, holes);
      final extents = holes.getBounds();
      final images = <Path, _Photo>{};
      final inner = Drawing2d._project(box.contents, origin, images);
      for (final (color, path) in inner) {
        if (!path.getBounds().overlaps(extents)) continue;
        final cropped = Path.combine(PathOperation.intersect, path, holes);
        if (cropped.getBounds().isEmpty) continue;
        paths.add((color, cropped));
        final photo = images[path];
        if (photo != null) photos[cropped] = photo;
      }
    }
    final clip = radius > 0 ||
        (box is Extrusion && (apertures != null || box.footprint != null));
    paths.add((a.color, outline));

    final length = Offset(height, a.z - b.z).distance;
    final scaleY = sign * height / length;
    Float64List transform(double offset) => Float64List.fromList([
      sign, 0, 0, 0,
      0, scaleY, 0, 0,
      0, 0, 1, 0,
      x + sign * offset, y, 0, 1,
    ]);
    final image = a.image;
    if (image != null) {
      photos[outline] = _Photo(image, transform(0), part.width, length);
    }

    void append(Drawing artwork, double offset) {
      if (artwork.isEmpty) return;
      final matrix = transform(offset);
      for (final (color, path) in artwork) {
        final shape = path.transform(matrix);
        final projected = clip
            ? Path.combine(PathOperation.intersect, shape, outline)
            : shape;
        paths.add((color, projected));
      }
    }

    void flattenRelief(List<FaceRelief> features, double offset) {
      for (final detail in features) {
        append([(detail.color, Path()..addPolygon(detail.ring, true))], offset);
        flattenRelief(detail.children, offset);
      }
    }

    final step = a.pitch ?? part.width;
    final count = (part.width / step).round();
    for (var i = 0; i < count; i++) {
      append(a.drawing, step * i);
      flattenRelief(a.relief, step * i);
    }
    append(a.marking, 0);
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
