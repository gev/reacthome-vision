import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue/module.dart';
import 'package:music/music.dart';

/// Notes, chords, rests and whole phrases are interchangeable in a sequence.
final scoreModule = nativeModule('music.score', [
  ('note', _named((p) => p.single([_pitch(p.properties['pitch'])]))),
  ('line', IrNativeFunc((value) => _checked(() => _line(value)))),
  ('rest', _named((p) => Phrase([Step([], p.fraction('length'))]))),
  (
    'chord',
    _named((p) {
      final pitches = p.items('pitches').map(_pitch);
      if (pitches.isEmpty) throw const FormatException('Empty chord');
      return p.single(pitches);
    }),
  ),
  (
    'phrase',
    IrSpecial(
      (args) => sequenceAll(args.map(eval).toList()).bind(
        (values) => _checked(
          () => Phrase(values.expand((item) => _phrase(item).steps)),
        ),
      ),
    ),
  ),
  (
    'transpose',
    _named(
      (p) => _phrase(p.properties['phrase']).transpose(p.number('semitones')),
    ),
  ),
  (
    'retrograde',
    IrNativeFunc((arg) => _checked(() => _phrase(arg).retrograde())),
  ),
  (
    'augment',
    _named(
      (p) => _phrase(p.properties['phrase']).stretch(p.fraction('factor')),
    ),
  ),
  ('part', _named(_part)),
  (
    'score',
    _named(
      (p) => _scoreValue(
        Score(
          p.text('title'),
          p
              .items('parts')
              .map(
                (item) =>
                    to<Part>(item) ??
                    (throw const FormatException('Expected a part')),
              ),
          tempo: p.number('tempo', 120),
          meter: p.meter(),
          tempos: p.changes('tempos'),
        ),
      ),
    ),
  ),
]);

Part _part(IrObject p) {
  final phrase = p.properties['phrase'];
  if (phrase != null && p.properties['voices'] != null) {
    throw const FormatException('Use either :phrase or :voices');
  }
  final voices = phrase == null
      ? p.items('voices').map(_phrase).toList()
      : [_phrase(phrase)];
  if (voices.isEmpty) {
    throw const FormatException('Expected at least one voice');
  }
  return Part(
    p.text('name'),
    voices.first,
    additionalVoices: voices.skip(1),
    program: p.number('program', 0),
    programs: p.changes('programs'),
    volume: p.changes('volume'),
    pan: p.number('pan', 64),
    percussion: switch (p.properties['percussion']) {
      null => false,
      IrBool(:final value) => value,
      _ => throw const FormatException('Expected boolean :percussion'),
    },
  );
}

/// Compact notation for long phrases. The quoted rows keep pitches and
/// durations symbolic, and expand to the same steps as note/chord/rest.
Phrase _line(Ir value) {
  if (value is! IrList) throw const FormatException('Expected a list of steps');
  return Phrase(
    value.elements.map((row) {
      if (row is! IrList ||
          row.elements.length < 2 ||
          row.elements.length > 3) {
        throw const FormatException('Expected (pitch length [velocity])');
      }
      final fields = row.elements;
      final length = _fraction(fields[1], 'length');
      final pitches = fields.first;
      if (pitches == const IrSymbol('rest')) {
        if (fields.length != 2) {
          throw const FormatException('Expected (rest length)');
        }
        return Step([], length);
      }
      final velocity = fields.length == 2 ? 88 : toInt(fields.last);
      if (velocity == null) {
        throw const FormatException('Expected integer velocity');
      }
      if (pitches is IrList && pitches.elements.isEmpty) {
        throw const FormatException('Empty chord');
      }
      return Step(
        pitches is IrList ? pitches.elements.map(_pitch) : [_pitch(pitches)],
        length,
        velocity: velocity,
      );
    }),
  );
}

Rational _fraction(Ir? value, String key) {
  if (value is IrInteger && value.value > 0) {
    return Rational.fromInt(value.value);
  }
  if (value is IrSymbol) {
    final match = RegExp(r'^([1-9][0-9]*)/([1-9][0-9]*)$')
        .firstMatch(value.value);
    if (match != null) {
      return Rational(BigInt.parse(match[1]!), BigInt.parse(match[2]!));
    }
  }
  throw FormatException('Expected positive :$key, e.g. 1/8');
}

Pitch _pitch(Ir? value) => switch (value) {
  IrSymbol(:final value) => Pitch.parse(value),
  _ => throw const FormatException('Expected a pitch symbol such as C4'),
};

Phrase _phrase(Ir? value) =>
    to<Phrase>(value) ??
    (throw const FormatException('Expected a note, rest, chord or phrase'));

Ir _named(Object Function(IrObject) build) => IrNativeFunc(
  (arg) => _checked(() {
    if (arg is! IrObject) {
      throw const FormatException('Expected named arguments');
    }
    return build(arg);
  }),
);

Eval<Ir> _checked(Object Function() build) {
  try {
    return Eval.pure(toIr(build()));
  } on FormatException catch (error) {
    return throwError(wrongArgumentType([error.message]));
  }
}

extension on IrObject {
  String text(String key) => switch (properties[key]) {
    IrString(:final value) => value,
    _ => throw FormatException('Expected string :$key'),
  };

  int number(String key, [int? fallback]) {
    if (properties[key] == null && fallback != null) return fallback;
    return toInt(properties[key]) ??
        (throw FormatException('Expected integer :$key'));
  }

  Iterable<Ir> items(String key) => switch (properties[key]) {
    IrList(:final elements) => elements,
    _ => throw FormatException('Expected list :$key'),
  };

  Meter meter() {
    final arg = properties['meter'];
    if (arg == null) return Meter.common;
    if (arg is IrSymbol) {
      final match = RegExp(r'^([0-9]{1,3})/([0-9]{1,3})$')
          .firstMatch(arg.value);
      if (match != null) {
        return Meter(int.parse(match[1]!), int.parse(match[2]!));
      }
    }
    throw const FormatException(
      'Expected :meter 3/4 or another time signature',
    );
  }

  Rational fraction(String key) => _fraction(properties[key], key);

  Iterable<Change> changes(String key) sync* {
    if (properties[key] == null) return;
    for (final row in items(key)) {
      if (row is! IrList ||
          row.elements.length != 2 ||
          row.elements.last is! IrInteger) {
        throw FormatException('Expected (position integer) in :$key');
      }
      final start = row.elements.first;
      final at = start == const IrInteger(0)
          ? Rational.zero
          : _fraction(start, key);
      yield (at: at, value: (row.elements.last as IrInteger).value);
    }
  }

  Phrase single(Iterable<Pitch> pitches) => Phrase([
    Step(pitches, fraction('length'), velocity: number('velocity', 88)),
  ]);
}

/// Expose immutable score data without expanding notes for every menu item.
IrNativeValue _scoreValue(Score score) {
  late final tracks = _trackData(score);
  return IrNativeValue(
    Value(
      score,
      getters: {
        'title': Eval.pure(toIr(score.title)),
        'tempo': Eval.pure(toIr(score.tempo)),
        'beats': Eval.pure(toIr(score.meter.beats)),
        'unit': Eval.pure(toIr(score.meter.unit)),
        'duration-ms': Eval.pure(toIr(score.duration.inMilliseconds)),
        'quarters': Eval.pure(toIr(score.length.toDouble() * 4)),
        'tracks': getRuntime().map((_) => tracks),
      },
    ),
  );
}

IrList _trackData(Score score) => IrList([
  for (final (index, part) in score.parts.indexed) _track(index, part),
]);

IrObject _track(int index, Part track) {
  final pitches = <int>{};
  final notes = <Ir>[];
  for (final voice in track.voices) {
    for (final (:start, :step) in voice.timeline) {
      for (final pitch in step.pitches) {
        pitches.add(pitch.key);
        notes.add(
          IrObject({
            'start': toIr(start.toDouble() * 4),
            'length': toIr(step.length.toDouble() * 4),
            'key': toIr(pitch.key),
            'velocity': toIr(step.velocity),
          }),
        );
      }
    }
  }
  return IrObject({
    'index': toIr(index),
    'name': toIr(track.name),
    'percussion': toIr(track.percussion),
    'pitches': toIr(pitches.toList()..sort()),
    'notes': IrList(notes),
  });
}
