import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:music/music.dart';

/// A static, pitch-scaled lane per instrument. All lanes share a time axis.
class PhraseRoll extends StatelessWidget {
  const PhraseRoll(this.part, this.length, this.color, {super.key});
  final Part part;
  final Rational length;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
    label: part.name,
    child: RepaintBoundary(
      child: CustomPaint(
        size: const Size(double.infinity, 104),
        painter: _RollPainter(part.phrase, length, color),
      ),
    ),
  );
}

class _RollPainter extends CustomPainter {
  _RollPainter(this.phrase, this.length, this.color);
  final Phrase phrase;
  final Rational length;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(area, const Radius.circular(12));
    canvas.save();
    canvas.clipRRect(shape);
    final ink = Paint()..color = color.withValues(alpha: 0.06);
    canvas.drawRect(area, ink);
    final beats = length.toDouble() * 4;
    final step = math.max(1, (beats * 6 / math.max(size.width, 1)).ceil());
    for (var i = 0; i < beats; i += step) {
      final x = size.width * i / beats;
      ink.color = color.withValues(alpha: i % 4 == 0 ? 0.32 : 0.10);
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), ink);
    }
    final keys = phrase.steps.expand((s) => s.pitches).map((p) => p.key);
    if (keys.isNotEmpty) {
      final low = keys.reduce(math.min), high = keys.reduce(math.max);
      final dy = math.min(10.0, (size.height - 18) / (high - low + 1));
      final center = (low + high) / 2;
      for (final (:start, :step) in phrase.timeline) {
        final x = (start / length).toDouble() * size.width;
        final width = (step.length / length).toDouble() * size.width;
        ink.color = color.withValues(alpha: 0.45 + 0.55 * step.velocity / 127);
        for (final pitch in step.pitches) {
          final y = area.center.dy - (pitch.key - center) * dy;
          final note = Rect.fromLTWH(
            x + 1,
            y - dy * .4,
            math.max(1, width - 2),
            dy * .8,
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(note, const Radius.circular(3)),
            ink,
          );
        }
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RollPainter old) =>
      old.phrase != phrase || old.length != length || old.color != color;
}
