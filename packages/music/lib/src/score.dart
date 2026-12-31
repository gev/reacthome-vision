import 'dart:math' as math;

import 'package:rational/rational.dart';

/// Equal-tempered pitch. C4 is key 60, A4 is 440 Hz.
final class Pitch {
  Pitch(this.key) {
    if (key < 0 || key > 127) {
      throw FormatException('Pitch outside C-1..G9: $key');
    }
  }

  factory Pitch.parse(String name) {
    final match = RegExp(r'^([A-Ga-g])([#b]?)(-1|[0-9])$').firstMatch(name);
    if (match == null) throw FormatException('Invalid pitch: $name');
    final natural = const [
      0,
      2,
      4,
      5,
      7,
      9,
      11,
    ]['CDEFGAB'.indexOf(match[1]!.toUpperCase())];
    final accidental = switch (match[2]) {
      '#' => 1,
      'b' => -1,
      _ => 0,
    };
    return Pitch((int.parse(match[3]!) + 1) * 12 + natural + accidental);
  }

  final int key;
  double get hertz => 440.0 * math.pow(2, (key - 69) / 12);
}

/// All pitches in a step start together. An empty set represents a rest.
/// Score time is measured in whole notes, including at the end of a phrase.
final class Step {
  Step(Iterable<Pitch> pitches, this.length, {this.velocity = 88})
    : pitches = List.unmodifiable(pitches) {
    if (length <= Rational.zero) {
      throw const FormatException('Length must be positive');
    }
    if (velocity < 1 || velocity > 127) {
      throw const FormatException('Velocity must be in 1..127');
    }
    if (this.pitches.map((p) => p.key).toSet().length != this.pitches.length) {
      throw const FormatException('Duplicate pitch in chord');
    }
  }

  final List<Pitch> pitches;
  final Rational length;
  final int velocity;
}

final class Phrase {
  Phrase(Iterable<Step> steps) : steps = List.unmodifiable(steps) {
    if (this.steps.isEmpty) throw const FormatException('Empty phrase');
  }

  final List<Step> steps;
  late final Rational length = steps.fold<Rational>(
    Rational.zero,
    (t, s) => t + s.length,
  );

  Phrase transpose(int semitones) => Phrase(
    steps.map(
      (s) => Step(
        s.pitches.map((p) => Pitch(p.key + semitones)),
        s.length,
        velocity: s.velocity,
      ),
    ),
  );

  Phrase retrograde() => Phrase(steps.reversed);

  Phrase stretch(Rational factor) => Phrase(
    steps.map((s) => Step(s.pitches, s.length * factor, velocity: s.velocity)),
  );

  Iterable<({Rational start, Step step})> get timeline sync* {
    var start = Rational.zero;
    for (final step in steps) {
      yield (start: start, step: step);
      start += step.length;
    }
  }
}

final class Part {
  Part(
    this.name,
    this.phrase, {
    this.program = 0,
    this.percussion = false,
    this.pan = 64,
  }) {
    if (name.trim().isEmpty) throw const FormatException('Empty part name');
    if (pan < 0 || pan > 127) {
      throw const FormatException('Pan must be in 0..127');
    }
    if (percussion && (program != 0 || pan != 64)) {
      throw const FormatException(
        'Percussion tracks share the standard drum kit and pan',
      );
    }
    if (program < 0 || program > 127) {
      throw const FormatException('Program must be in 0..127');
    }
  }

  final String name;
  final Phrase phrase;
  final int program;

  /// Percussion parts share MIDI channel ten. Each pitch selects a drum.
  final bool percussion;

  /// MIDI controller 10, centered at 64.
  final int pan;
}

/// Written meter. Keep both numbers because 3/4 and 6/8 have different grids.
final class Meter {
  const Meter._(this.beats, this.unit);
  static const common = Meter._(4, 4);

  factory Meter(int beats, int unit) {
    if (beats < 1 ||
        beats > 255 ||
        unit < 1 ||
        unit > 128 ||
        (unit & (unit - 1)) != 0) {
      throw const FormatException('Expected a MIDI meter such as 3/4');
    }
    return Meter._(beats, unit);
  }

  final int beats;
  final int unit;
  Rational get length => Rational.fromInt(beats, unit);
  @override
  String toString() => '$beats/$unit';
}

final class Score {
  Score(
    this.title,
    Iterable<Part> parts, {
    this.tempo = 120,
    this.meter = Meter.common,
  }) : parts = List.unmodifiable(parts) {
    if (this.parts.isEmpty) throw const FormatException('Empty score');
    if (tempo <= 0) throw const FormatException('Tempo must be positive');
  }

  final String title;
  final Meter meter;
  final List<Part> parts;

  /// Quarter notes per minute.
  final int tempo;
  late final Rational length = parts
      .map((p) => p.phrase.length)
      .reduce((a, b) => a > b ? a : b);
  Duration get duration => Duration(
    microseconds: (length * Rational.fromInt(240000000, tempo)).round().toInt(),
  );
}
