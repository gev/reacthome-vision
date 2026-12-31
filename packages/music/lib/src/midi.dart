import 'dart:convert';
import 'dart:typed_data';

import 'package:rational/rational.dart';

import 'score.dart';

const _ppq = 960;

/// SMF type 1. Quantize absolute boundaries only, so tuplets never drift.
Uint8List encodeMidi(Score score) {
  if (score.parts.length > 65534) {
    throw const FormatException('Too many MIDI tracks');
  }
  if (score.parts.where((part) => !part.percussion).length > 15) {
    throw const FormatException('MIDI supports 15 melodic parts here');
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
    (score.parts.length + 1) >> 8,
    (score.parts.length + 1) & 255,
    _ppq >> 8,
    _ppq & 255,
  ]);
  final conductor = _Track(score.title)
    ..tempo(0, score.tempo)
    ..event(0, [
      0xff,
      0x58,
      4,
      score.meter.beats,
      score.meter.unit.bitLength - 1,
      24,
      8,
    ]);
  for (final point in score.tempos) {
    conductor.tempo(_ticks(point.at), point.value);
  }
  conductor.end(score.length);
  track(conductor);

  var nextMelodic = 0;
  for (final part in score.parts) {
    // Keep distinct percussion tracks on General MIDI channel ten.
    if (nextMelodic == 9) nextMelodic++;
    final channel = part.percussion ? 9 : nextMelodic++;
    final out = _Track(part.name);
    if (!part.percussion) {
      out.event(0, [0xc0 | channel, part.program]);
      if (part.pan != 64) out.event(0, [0xb0 | channel, 10, part.pan]);
    }
    // Merge simultaneous voices without truncating sustained notes. At
    // equal ticks release old notes, apply controls, then start new notes.
    final events = <({int tick, int order, List<int> data})>[];
    for (final change in part.programs) {
      events.add((
        tick: _ticks(change.at),
        order: 1,
        data: [0xc0 | channel, change.value],
      ));
    }
    for (final change in part.volume) {
      events.add((
        tick: _ticks(change.at),
        order: 1,
        data: [0xb0 | channel, 7, change.value],
      ));
    }
    for (final voice in part.voices) {
      for (final (:start, :step) in voice.timeline) {
        if (step.pitches.isEmpty) continue;
        final on = _ticks(start), off = _ticks(start + step.length);
        if (off == on) {
          throw const FormatException('Note shorter than MIDI resolution');
        }
        for (final pitch in step.pitches) {
          events.add((
            tick: on,
            order: 2,
            data: [0x90 | channel, pitch.key, step.velocity],
          ));
          events.add((
            tick: off,
            order: 0,
            data: [0x80 | channel, pitch.key, 0],
          ));
        }
      }
    }
    events.sort((a, b) {
      final time = a.tick.compareTo(b.tick);
      return time != 0 ? time : a.order.compareTo(b.order);
    });
    for (final event in events) {
      out.event(event.tick, event.data);
    }
    out.end(part.length);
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

  void tempo(int tick, int bpm) {
    final micros = (60000000 / bpm).round();
    if (micros < 1 || micros > 0xffffff) {
      throw const FormatException('Tempo is outside the MIDI range');
    }
    event(tick, [
      0xff,
      0x51,
      3,
      micros >> 16,
      (micros >> 8) & 255,
      micros & 255,
    ]);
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
