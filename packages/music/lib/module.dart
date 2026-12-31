import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue/module.dart';
import 'package:music/music.dart';

/// Notes, chords, rests and whole phrases are interchangeable in a sequence.
final scoreModule = nativeModule('music.score', [
  ('note', _named((p) => p.single([_pitch(p.properties['pitch'])]))),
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
  (
    'part',
    _named(
      (p) => Part(
        p.text('name'),
        _phrase(p.properties['phrase']),
        program: p.number('program', 0),
        pan: p.number('pan', 64),
        percussion: switch (p.properties['percussion']) {
          null => false,
          IrBool(:final value) => value,
          _ => throw const FormatException('Expected boolean :percussion'),
        },
      ),
    ),
  ),
  (
    'score',
    _named(
      (p) => Score(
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
      ),
    ),
  ),
]);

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

  Rational fraction(String key) {
    final value = properties[key];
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

  Phrase single(Iterable<Pitch> pitches) => Phrase([
    Step(pitches, fraction('length'), velocity: number('velocity', 88)),
  ]);
}
