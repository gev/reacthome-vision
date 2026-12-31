import 'package:flutter_test/flutter_test.dart';
import 'package:music/composition.dart';
import 'package:music/music.dart';

Score readPhrase(String expr) => readComposition('''
  (module test
    (export piece)
    (def piece (score :title "test" :tempo 120 :parts (
      (part :name "Lead" :phrase $expr)))))
''');

void main() {
  test('pitch spelling, octave boundaries and reference tuning', () {
    expect(Pitch.parse('C-1').key, 0);
    expect(Pitch.parse('Db4').key, Pitch.parse('C#4').key);
    expect(Pitch.parse('B#3').key, Pitch.parse('C4').key);
    expect(Pitch.parse('G9').key, 127);
    expect(Pitch.parse('A4').hertz, 440);
    expect(() => Pitch.parse('G#9'), throwsFormatException);
  });

  test('nesting and chord transforms preserve exact fractional time', () {
    final score = readPhrase('''
      (augment :factor 3/2 :phrase (retrograde
        (transpose :semitones -2 :phrase (phrase
          (note :pitch C4 :length 1/12)
          (rest :length 1/12)
          (chord :pitches (D4 F4) :length 1/6 :velocity 75)))))
    ''');
    final events = score.parts.single.phrase.timeline.toList();
    expect(events.first.step.pitches.map((p) => p.key), [60, 63]);
    expect(events.first.step.velocity, 75);
    expect(events[1].step.pitches, isEmpty);
    expect(events.last.start, Rational.fromInt(3, 8));
    expect(events.last.step.pitches.single.key, 58);
    expect(score.length, Rational.fromInt(1, 2));
    expect(score.duration, const Duration(seconds: 1));
  });

  test('pitch and ratio symbols are data in chords and function arguments', () {
    final score = readComposition("""
      (module test
        (export piece)
        (def (hit p t) (note :pitch p :length t))
        (def motif (phrase
          (chord :pitches (F4 A4 E5) :length 3/8 :velocity 78)
          (hit C5 1/8) (rest :length 1/8)
          (note :pitch G4 :length 1/8) (hit A4 1/4)))
        (def piece (score :title "C4 1/8" :parts (
          (part :name "F#4" :phrase motif)))))
    """);
    expect(score.length, Rational.fromInt(1));
    expect(score.title, 'C4 1/8');
    final steps = score.parts.single.phrase.steps;
    expect(steps.first.pitches.map((p) => p.key), [65, 69, 76]);
    expect(steps.first.velocity, 78);
    expect(steps[1].pitches.single.key, 72);
    expect(steps[2].pitches, isEmpty);
  });

  test('explicit Glue quotes and accidentals retain symbol semantics', () {
    final score = readPhrase(
      "(phrase (note :pitch 'Bb3 :length '1/8) (chord :pitches '(C#4 E4) :length 7/8))",
    );
    final steps = score.parts.single.phrase.steps;
    expect(steps.first.pitches.single.key, 58);
    expect(steps.last.pitches.map((p) => p.key), [61, 64]);
  });

  test('bad input reaches the caller as a Glue evaluation error', () {
    for (final form in [
      '(note :pitch H4 :length 1/8)',
      '(note :pitch "C4" :length 1/8)',
      '(note :pitch C4 :length "1/8")',
      '(chord :pitches (G4 "C5") :length 1/4)',
      '(rest :length 1/0)',
      '(rest :length -1)',
      '(note :pitch C4 :velocity 128 :length 1)',
      '(chord :pitches (A4 A4) :length 1/2)',
      '(phrase (rest :length 1) "not music")',
      '(transpose :phrase (note :pitch C-1 :length 1) :semitones -1)',
    ]) {
      expect(() => readPhrase(form), throwsFormatException, reason: form);
    }
  });

  test('written meter preserves compound signatures and defaults to 4/4', () {
    final score = readPhrase('(rest :length 1)');
    expect(score.meter.toString(), '4/4');
    expect(Meter(6, 8).toString(), '6/8');
    expect(Meter(6, 8).length, Meter(3, 4).length);
    expect(() => Meter(0, 4), throwsFormatException);
    expect(() => Meter(3, 5), throwsFormatException);
  });

  test('quoted lines become ordinary phrases, including chords and rests', () {
    final score = readPhrase("""
      (transpose :semitones 2 :phrase
        (line '((C4 1/8 63) (rest 1/8) ((E4 G4) 1/4))))
    """);
    final steps = score.parts.single.phrase.steps;
    expect(steps.first.pitches.single.key, 62);
    expect(steps.first.velocity, 63);
    expect(steps[1].pitches, isEmpty);
    expect(steps.last.pitches.map((p) => p.key), [66, 69]);
    expect(score.length, Rational.fromInt(1, 2));
    for (final bad in [
      "(line '())",
      "(line '((D4 1/0)))",
      "(line '((rest 1/8 60)))",
      "(line '((() 1/8)))",
      "(line '((C4 1/4 200)))",
      "(line '((C4)))",
    ]) {
      expect(() => readPhrase(bad), throwsFormatException, reason: bad);
    }
  });

  test('voices overlap and the longest voice determines duration across tempo changes', () {
    final score = readComposition("""
      (module voices
        (export piece)
        (def piece (score :title "Two voices" :tempo 120 :tempos '((1/4 60))
          :parts (list
            (part :name "Keys" :program 4 :programs '((1/4 8)) :volume '((0 100) (1/4 96))
              :voices (list (line '((C4 3/8 80)))
                            (line '((rest 1/8) (E4 1/8 75) (G4 1/4 86)))))))))
    """);
    expect(score.parts.single.voices, hasLength(2));
    expect(score.length, Rational.fromInt(1, 2));
    expect(score.duration, const Duration(milliseconds: 1500));
    final bytes = encodeMidi(score);
    expect(
      bytes,
      containsAllInOrder([
        0x90,
        60,
        80,
        0x90,
        64,
        75,
        0x80,
        64,
        0,
        0xc0,
        8,
        0x90,
        67,
        86,
        0x80,
        60,
        0,
        0x80,
        67,
        0,
      ]),
    );
  });

  test('changes must be ordered, in range and inside the part', () {
    final phrase = readPhrase('(rest :length 1)').parts.single.phrase;
    for (final positions in [
      [(at: Rational.fromInt(2), value: 64)],
      [(at: Rational.zero, value: 128)],
      [(at: Rational.fromInt(1, 4), value: 75), (at: Rational.zero, value: 50)],
    ]) {
      expect(
        () => Part('test', phrase, volume: positions),
        throwsFormatException,
      );
    }
    expect(
      () => Score(
        'test',
        [Part('test', phrase)],
        tempos: [(at: Rational.fromInt(1, 2), value: 0)],
      ),
      throwsFormatException,
    );
  });

  test('track endings retain trailing rests and skip percussion channel', () {
    final part = readPhrase('''(phrase (note :pitch C4 :length 1/4)
      (rest :length 3/4))''').parts.single;
    final bytes = encodeMidi(Score('Ten', List.filled(10, part)));
    expect(bytes.take(4), 'MThd'.codeUnits);
    expect(bytes[11], 11);
    expect(bytes, containsAllInOrder([0xca, 0, 0, 0x9a, 60, 88]));
    expect(bytes.sublist(bytes.length - 5), [0x96, 0x40, 0xff, 0x2f, 0]);
    expect(
      () => encodeMidi(Score('Overflow', List.filled(16, part))),
      throwsFormatException,
    );
    expect(
      () => encodeMidi(readPhrase('(note :pitch C4 :length 1/9000)')),
      throwsFormatException,
    );
  });
}
