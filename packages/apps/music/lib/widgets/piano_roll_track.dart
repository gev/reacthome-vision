import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Start and length are measured in quarter notes.
typedef RollNote = ({double start, double length, int key, int velocity});

/// Draws a single track within the bounds supplied by its parent.
class PianoRollTrack extends StatelessWidget {
  const PianoRollTrack({
    super.key,
    required this.notes,
    required this.percussion,
    required this.quarters,
    required this.beats,
    required this.unit,
    required this.color,
  });

  final List<RollNote> notes;
  final bool percussion;
  final double quarters;
  final int beats;
  final int unit;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _TrackPainter(this));
}

class _TrackPainter extends CustomPainter {
  _TrackPainter(this.track);

  final PianoRollTrack track;
  final _inks = <int, Paint>{};

  // Keep the pitch layout across resizes. Drums occupy consecutive rows.
  late final _pitches = track.notes.map((n) => n.key).toSet().toList()..sort();
  late final _rows = {
    for (final (i, key) in _pitches.indexed) key: track.percussion ? i : key,
  };

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()..color = track.color.withValues(alpha: 0.06);
    canvas.drawRect(Offset.zero & size, paint);
    _grid(canvas, size, paint);
    if (track.notes.isNotEmpty) _notes(canvas, size);
  }

  void _grid(Canvas canvas, Size size, Paint paint) {
    final beats = track.quarters * track.unit / 4;
    final pixels = size.width / beats;
    final count = beats.ceil();

    void stripes(int step, double alpha) {
      paint.color = track.color.withValues(alpha: alpha);
      for (var i = 0; i < count; i += step) {
        canvas.drawRect(
          Rect.fromLTWH(i * pixels - 0.5, 0, 1, size.height),
          paint,
        );
      }
    }

    if (pixels < 6) {
      final bars = (14 / (pixels * track.beats)).ceil();
      stripes(track.beats * bars, 0.14);
    } else {
      stripes(1, 0.10);
      stripes(track.beats, 0.24);
    }
  }

  void _notes(Canvas canvas, Size size) {
    final low = _rows[_pitches.first]!;
    final high = _rows[_pitches.last]!;
    final dy = ((size.height - 8) / (high - low + 1)).clamp(0.0, 10.0);
    final height = math.max(2.0, 0.8 * dy);
    final top = (size.height - height) / 2 + dy * ((low + high) / 2);
    final dx = size.width / track.quarters;
    final gap = math.min(1.7, dx * 0.06);

    for (final note in track.notes) {
      final rect = Rect.fromLTWH(
        note.start * dx + gap / 2,
        top - _rows[note.key]! * dy,
        math.max(1.35, note.length * dx - gap),
        height,
      );
      final ink = _inks[note.velocity] ??= _notePaint(note.velocity);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(3)),
        ink,
      );
    }
  }

  Paint _notePaint(int velocity) =>
      Paint()
        ..color = track.color.withValues(alpha: 0.45 + velocity * (0.55 / 127));

  @override
  bool shouldRepaint(_TrackPainter oldDelegate) {
    final old = oldDelegate.track;
    return track.notes != old.notes ||
        track.percussion != old.percussion ||
        track.quarters != old.quarters ||
        track.beats != old.beats ||
        track.unit != old.unit ||
        track.color != old.color;
  }
}
