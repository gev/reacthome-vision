import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:music/music.dart';

import 'piece.dart';

/// A static, pitch-scaled lane per instrument. All lanes share a time axis.
class PhraseRoll extends StatelessWidget {
  const PhraseRoll(
    this.part,
    this.length,
    this.meter,
    this.color, {
    this.height = 104,
    super.key,
  });
  final Lane part;
  final double height;
  final double length;
  final Meter meter;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
    label: part.name,
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size(double.infinity, height),
        painter: _RollPainter(part, length, meter, color),
      ),
    ),
  );
}

class _RollPainter extends CustomPainter {
  _RollPainter(this.part, this.length, this.meter, this.color);
  final Lane part;
  final double length;
  final Meter meter;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(area, const Radius.circular(8));
    canvas.save();
    canvas.clipRRect(shape);
    final ink = Paint()..color = color.withValues(alpha: 0.06);
    canvas.drawRect(area, ink);
    final beats = length * meter.unit / 4;
    // Thin dense grids by whole bars and keep the note marks visible.
    final beatWidth = size.width / beats;
    var step = 1;
    if (beatWidth < 6) {
      step = meter.beats;
      while (step * beatWidth < 14 && step < beats) {
        step *= 2;
      }
    }
    for (var i = 0; i < beats; i += step) {
      final x = size.width * i / beats;
      ink.color = color.withValues(
        alpha: step > 1
            ? 0.14
            : i % meter.beats == 0
            ? 0.32
            : 0.10,
      );
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), ink);
    }
    final keys = part.notes.map((n) => n.key).toSet().toList()..sort();
    if (keys.isNotEmpty) {
      // Drum pitches select instruments, so omit unused keys between them.
      final low = part.percussion ? 0 : keys.first;
      final high = part.percussion ? keys.length - 1 : keys.last;
      final dy = math.min(10.0, (size.height - 8) / (high - low + 1));
      final center = (low + high) / 2;
      for (final n in part.notes) {
        final x = n.start / length * size.width;
        final width = n.length / length * size.width;
        ink.color = color.withValues(alpha: 0.45 + 0.55 * n.velocity / 127);
        final row = part.percussion ? keys.indexOf(n.key) : n.key;
        final y = area.center.dy - (row - center) * dy;
        final note = Rect.fromLTWH(
          x + math.min(.85, width * .12),
          y - math.max(1, dy * .4),
          math.max(1.35, width - math.min(1.7, width * .24)),
          math.max(2, dy * .8),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(note, const Radius.circular(3)),
          ink,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RollPainter old) =>
      old.part != part ||
      old.length != length ||
      old.meter != meter ||
      old.color != color;
}
