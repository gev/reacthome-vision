import 'dart:convert';
import 'dart:typed_data';

import 'package:rational/rational.dart';

import 'score.dart';

const _ppq = 960;

/// SMF type 1. Quantize absolute boundaries only, so tuplets never drift.
Uint8List encodeMidi(Score score) {
  if (score.parts.length > 15) {
    throw const FormatException('MIDI supports 15 melodic parts here');
  }
  final micros = (60000000 / score.tempo).round();
  if (micros < 1 || micros > 0xffffff) {
    throw const FormatException('Tempo is outside the MIDI range');
  }
  final bytes = BytesBuilder();
  void track(_Track track) {
    final data = track.bytes.takeBytes();
    bytes.add(ascii.encode('MTrk'));
    bytes.add((ByteData(4)..setUint32(0, data.length)).buffer.asUint8List());
    bytes.add(data);
  }

  bytes.add(ascii.encode('MThd'));
  bytes.add([
    0,
    0,
    0,
    6,
    0,
    1,
    0,
    score.parts.length + 1,
    _ppq >> 8,
    _ppq & 255,
  ]);
  track(
    _Track(score.title)
      ..event(0, [
        0xff,
        0x51,
        3,
        micros >> 16,
        (micros >> 8) & 255,
        micros & 255,
      ])
      ..end(score.length),
  );

  for (final (index, part) in score.parts.indexed) {
    // General MIDI channel ten is reserved for drums.
    final channel = index < 9 ? index : index + 1;
    final out = _Track(part.name)..event(0, [0xc0 | channel, part.program]);
    for (final (:start, :step) in part.phrase.timeline) {
      if (step.pitches.isEmpty) continue;
      final on = _ticks(start), off = _ticks(start + step.length);
      if (off == on) {
        throw const FormatException('Note shorter than MIDI resolution');
      }
      for (final pitch in step.pitches) {
        out.event(on, [0x90 | channel, pitch.key, step.velocity]);
      }
      for (final pitch in step.pitches) {
        out.event(off, [0x80 | channel, pitch.key, 0]);
      }
    }
    out.end(part.phrase.length);
    track(out);
  }
  return bytes.takeBytes();
}

int _ticks(Rational time) =>
    (time * Rational.fromInt(4 * _ppq)).round().toInt();

final class _Track {
  _Track(String name) {
    final text = utf8.encode(name);
    event(0, [0xff, 3, ..._variable(text.length), ...text]);
  }

  final bytes = BytesBuilder();
  int _last = 0;

  void event(int tick, List<int> data) {
    bytes.add(_variable(tick - _last));
    bytes.add(data);
    _last = tick;
  }

  void end(Rational time) => event(_ticks(time), [0xff, 0x2f, 0]);

  static List<int> _variable(int n) {
    if (n < 0 || n > 0x0fffffff) {
      throw const FormatException('MIDI delta out of range');
    }
    final result = [n & 127];
    while ((n >>= 7) > 0) {
      result.add(128 | (n & 127));
    }
    return result.reversed.toList();
  }
}
