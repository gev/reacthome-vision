import 'dart:math' as math;
import 'dart:ui';

import 'package:vision_3d/sections/model.dart';

/// Texture coordinates stay in millimetres until all tiles have been placed.
/// Instances of the same profile share their ink, including repeated artwork.
final class SectionAtlas {
  final _tiles = <(Object, double, double), Rect>{};
  double _width = 0, _height = 0;

  Rect tile(Color color, [SectionEdge? edge, double w = 1, double h = 1]) {
    final (Object, double, double) key;
    if (edge != null &&
        (edge.image != null || edge.drawing.isNotEmpty || edge.marking.isNotEmpty)) {
      key = (edge, w, h);
    } else {
      key = (color, 1.0, 1.0);
    }
    return _tiles.putIfAbsent(key, () {
      final rect = Rect.fromLTWH(1, _height + 1, key.$2, key.$3);
      _width = math.max(_width, rect.right + 1);
      _height = rect.bottom + 1;
      return rect;
    });
  }

  double get width => _width;
  double get height => _height;

  /// Runs once per model or device change. The image can be imported directly
  /// by Impeller, without encoding, reading pixels back or writing a file.
  Future<Image> rasterize() async {
    final density = math.min(16.0, 4096 / math.max(width, height));
    final w = (width * density).ceil(), h = (height * density).ceil();
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder)..scale(w / width, h / height);
    final paint = Paint();

    void draw(Drawing drawing) {
      for (final (color, path) in drawing) {
        canvas.drawPath(path, paint..color = color);
      }
    }

    for (final entry in _tiles.entries) {
      final source = entry.key.$1;
      final rect = entry.value;
      // Extend the base colour into the gutter for bilinear filtering.
      paint.color = source is SectionEdge ? source.color : source as Color;
      canvas.drawRect(rect.inflate(1), paint);
      if (source is! SectionEdge) continue;
      canvas.save();
      canvas.clipRect(rect);
      canvas.translate(rect.left, rect.top);
      source.image?.draw(canvas, rect.width, rect.height);
      final step = source.pitch ?? rect.width;
      final count = (rect.width / step).round();
      canvas.save();
      for (var i = 0; i < count; i++) {
        draw(source.drawing);
        canvas.translate(step, 0);
      }
      canvas.restore();
      draw(source.marking);
      canvas.restore();
    }
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(w, h);
    } finally {
      picture.dispose();
    }
  }
}
