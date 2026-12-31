import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glue/compile.dart';
import 'package:glue/ir.dart';
import 'package:glue/lib/module.dart';
import 'package:glue/module.dart';
import 'package:glue/module/registration.dart';
import 'package:glue/module/registry.dart';
import 'package:glue/runtime.dart';
import 'package:music/composition.dart';
import 'package:music/module.dart';
import 'package:music/music.dart';
import 'package:music/parser.dart';
import 'package:music_app/src/piece.dart' show Piece;
import 'package:music_app/src/player.dart';
import 'package:music_app/src/roll.dart';
import 'package:music_app/src/soundfont.dart';
import 'package:soundfont_kit/soundfont_kit.dart';
import 'package:vision/glue/env.dart';
import 'package:vision/glue/lib/widgets/app.dart';
import 'package:vision/glue/lib/widgets/current_theme.dart';
import 'package:vision/glue/runtime/local/local_logger.dart';
import 'package:vision/glue/runtime/reactive_runtime.dart';
import 'package:vision/glue/runtime/scope.dart';
import 'package:vision/widgets/vision_app.dart';

String source(String name) => File('glue/$name.glue').readAsStringSync();
Ir compileSource(String code) => musicParser
    .parse(code)
    .match((e) => throw FormatException(e.message), compile);

class _Host extends ReactiveRuntime {
  _Host(OpenOutput open, {MidiPicker? pickMidi})
    : runtime = Runtime.initial(
        envFromModules([
          moduleModule,
          scoreModule,
          playerModule(open: open, pickMidi: pickMidi),
          nativeModule('ui', [('app', app), ('current-theme', currentTheme)]),
        ]).addAll(visionEnv),
      ),
      super(log: LocalLogger()) {
    for (final name in ['composition', 'flowers', 'tidal', 'main']) {
      final module = parseModule(compileSource(source(name)))
          .match((e) => throw FormatException(e), (v) => v);
      reregisterModule(runtime.registry, module);
    }
  }

  @override
  final Runtime runtime;
  @override
  void loadModule(String name) {}
  @override
  Future<Iterable<ModuleExpr>> preloadModules() async => [];

  Widget screen() => Scope(
    log: log,
    reactiveRuntime: this,
    child: const VisionApp(title: 'Music Glue'),
  );
}

class _Output implements ScoreOutput {
  @override
  bool playing = false;
  @override
  bool paused = false;
  bool closed = false;
  @override
  Duration position = Duration.zero;
  @override
  Duration get duration => const Duration(seconds: 40);
  final events = StreamController<void>.broadcast();
  @override
  Stream<void> get changes => events.stream;
  @override
  Future<void> play() async {
    playing = true;
    paused = false;
  }

  @override
  Future<void> pause() async {
    playing = false;
    paused = true;
  }

  @override
  Future<void> stop() async {
    playing = paused = false;
    position = Duration.zero;
  }

  @override
  Future<void> seek(Duration target) async {
    position = target;
  }

  @override
  Future<void> dispose() async {
    closed = true;
    await stop();
    await events.close();
  }
}

Future<void> _showPlayer(WidgetTester tester, _Host host) async {
  addTearDown(host.dispose);
  await tester.pumpWidget(host.screen());
  await tester.pump(const Duration(milliseconds: 1100));
  await tester.pumpAndSettle();
}

void main() {
  test('the original two-part fixture retains the exact chord timing', () {
    final score = readComposition(source('tidal'));
    final file = MidiReader.fromBytes(encodeMidi(score));
    final timeline = MidiTimeline.fromMidiFile(file);
    expect(file.format, 1);
    expect(file.tracks.map((t) => t.name), [
      'Tidal Glass',
      'Glass Keys',
      'Felt Bass',
    ]);
    expect(file.totalTicks, 16 * 960);
    expect(
      file.tracks
          .expand((t) => t.events)
          .whereType<ProgramChangeEvent>()
          .map((e) => e.program),
      [4, 32],
    );
    expect(
      file.tracks.first.events
          .whereType<SetTempoEvent>()
          .single
          .microsecondsPerQuarterNote,
      625000,
    );
    expect(timeline.getNotesForChannel(0), hasLength(24));
    expect(timeline.getNotesForChannel(1), hasLength(12));
    final chord = timeline
        .getNotesForChannel(0)
        .where((n) => n.start == Duration.zero);
    expect(chord.map((n) => n.note), unorderedEquals([65, 69, 76]));
    expect(chord.first.duration, const Duration(microseconds: 937500));
    expect(score.duration, const Duration(seconds: 10));
  });

  test('Jingle Bells exports separate melodic, sleigh and drum tracks', () {
    final score = readComposition(source('composition'));
    final file = MidiReader.fromBytes(encodeMidi(score));
    expect(score.parts, hasLength(7));
    expect(
      score.parts.map((p) => p.phrase.length),
      everyElement(Rational.fromInt(25)),
    );
    expect(score.duration, const Duration(seconds: 40));
    expect(file.format, 1);
    expect(file.tracks.map((t) => t.name), [
      'Jingle Bells',
      'Glockenspiel',
      'Celesta',
      'Pizzicato Strings',
      'Electric Piano',
      'Acoustic Bass',
      'Sleigh Bells',
      'Drums',
    ]);
    final events = file.tracks.expand((t) => t.events);
    expect(events.whereType<ProgramChangeEvent>().map((e) => e.program), [
      10,
      8,
      45,
      4,
      32,
    ]);
    expect(
      events
          .whereType<ControlChangeEvent>()
          .where((e) => e.controller == 10)
          .map((e) => e.value),
      [72, 49, 91, 36],
    );
    expect(file.totalTicks, 100 * 960);
    for (final (i, channel) in [0, 1, 2, 3, 4, 9, 9].indexed) {
      final notes = file.tracks[i + 1].events.whereType<NoteOnEvent>();
      expect(notes, isNotEmpty);
      expect(notes.map((n) => n.channel), everyElement(channel));
    }
    expect(
      file.tracks[6].events.whereType<NoteOnEvent>().map((n) => n.note).toSet(),
      {54, 83},
    );
    final lead = MidiTimeline.fromMidiFile(file).getNotesForChannel(0);
    expect(lead.first.note, 83);
    expect(lead.first.duration, const Duration(milliseconds: 200));
    expect(
      lead
          .firstWhere(
            (note) => note.start == const Duration(milliseconds: 25600),
          )
          .note,
      85,
    );
  });

  test('Waltz parts end together and the MIDI retains 3/4', () {
    final score = readComposition(source('flowers'));
    expect(score.title, 'Вальс цветов');
    expect(score.parts, hasLength(8));
    expect(score.duration, const Duration(minutes: 7, seconds: 30));
    expect(
      score.parts.map((p) => p.phrase.length),
      everyElement(Rational.fromInt(390 * 3, 4)),
    );
    final file = MidiReader.fromBytes(encodeMidi(score));
    final meter = file.tracks.first.events
        .whereType<TimeSignatureEvent>()
        .single;
    expect((meter.numerator, meter.denominator), (3, 4));
    expect(file.totalTicks, 390 * 3 * 960);
    expect(file.tracks, hasLength(9));
    for (final track in file.tracks.skip(1)) {
      expect(track.events.whereType<NoteOnEvent>(), isNotEmpty);
      expect(track.events.last.absoluteTick, file.totalTicks);
    }
  });

  test('local MIDI preserves chords and rejects non-MIDI data', () async {
    final dir = Directory.systemTemp.createTempSync('music-open-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/My piece.MIDI');
    await file.writeAsBytes(encodeMidi(readComposition(source('tidal'))));
    final loaded = await Piece.readMidi(file.path);
    expect(loaded.title, 'My piece');
    expect(loaded.lanes, hasLength(2));
    expect(loaded.lanes.first.notes.where((n) => n.start == 0), hasLength(3));
    expect(loaded.duration, const Duration(seconds: 10));
    final smpte = await file.readAsBytes();
    smpte[12] = 0xe7;
    await file.writeAsBytes(smpte);
    await expectLater(Piece.readMidi(file.path), throwsFormatException);
    await file.writeAsString('not a MIDI');
    await expectLater(Piece.readMidi(file.path), throwsFormatException);
  });

  testWidgets(
    'title selects a piece, stops the old score and accepts cancellation',
    (tester) async {
      final outputs = <_Output>[];
      final host = _Host((score) async {
        final result = _Output();
        outputs.add(result);
        return result;
      }, pickMidi: () async => null);
      await _showPlayer(tester, host);
      Future<void> tap(String label) async {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await tap('Play');
      await tap('Jingle Bells');
      await tap('Вальс цветов');
      expect(outputs.single.closed, isTrue);
      // StreamSubscription.cancel may complete in the root zone.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(find.text('Play'), findsOneWidget);
      expect(
        find.textContaining('3/4   ·   7:30   ·   8 tracks'),
        findsOneWidget,
      );
      expect(find.byType(PhraseRoll), findsNWidgets(8));
      await tap('Play');
      await tap('Вальс цветов');
      await tap('Open MIDI…');
      expect(outputs.last.playing, isTrue);
      await tap('Вальс цветов');
      await tap('Tidal Glass');
      expect(outputs.last.closed, isTrue);
      expect(find.textContaining('96 BPM'), findsOneWidget);
      expect(find.byType(PhraseRoll), findsNWidgets(2));
      await tap('Tidal Glass');
      await tap('Jingle Bells');
      expect(find.byType(PhraseRoll), findsNWidgets(7));
    },
  );

  testWidgets('Glue screen, transport, narrow layout and live score reload', (
    tester,
  ) async {
    final audio = _Output();
    final host = _Host((score) async => audio);
    await _showPlayer(tester, host);
    expect(find.text('Jingle Bells'), findsOneWidget);
    expect(find.byType(PhraseRoll), findsNWidgets(7));
    for (final label in ['−4 beats', '+4 beats', 'Ready']) {
      expect(find.text(label), findsNothing);
    }
    Future<void> press(String label) async {
      final target = find.text(label);
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await press('Play');
    expect(audio.playing, isTrue);
    expect(find.text('Playing'), findsNothing);
    audio.position = const Duration(seconds: 2);
    await press('Pause');
    expect(audio.paused, isTrue);
    expect(find.text('Paused'), findsNothing);
    await press('Resume');
    expect(audio.playing, isTrue);
    await press('Stop');
    expect(audio.position, Duration.zero);
    await press('Play');
    expect(
      host.tryRegisterModule((
        name: 'composition',
        expr: compileSource(
          source('composition').replaceFirst(':tempo 150', ':tempo 120'),
        ),
      )),
      isTrue,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('120 BPM'), findsOneWidget);
    expect(audio.closed, isTrue);
    await tester.binding.setSurfaceSize(const Size(320, 480));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('audio errors stay visible until a successful retry', (
    tester,
  ) async {
    var attempts = 0;
    await _showPlayer(
      tester,
      _Host((_) async {
        if (++attempts == 1) throw StateError('SoundFont unavailable');
        return _Output();
      }),
    );
    await tester.tap(find.text('Play'));
    await tester.pumpAndSettle();
    expect(find.textContaining('SoundFont unavailable'), findsOneWidget);
    await tester.tap(find.text('Play'));
    await tester.pumpAndSettle();
    expect(find.textContaining('SoundFont unavailable'), findsNothing);
    expect(find.text('Pause'), findsOneWidget);
  });

  testWidgets('a late audio load cannot play after disposal', (tester) async {
    final loading = Completer<ScoreOutput>();
    final output = _Output();
    await _showPlayer(tester, _Host((_) => loading.future));
    await tester.tap(find.text('Play'));
    await tester.pumpAndSettle();
    expect(find.text('Loading…'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    loading.complete(output);
    await tester.pump();
    expect(output.closed, isTrue);
    expect(output.playing, isFalse);
  });
}
