import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glue/compile.dart';
import 'package:glue/ir.dart';
import 'package:music/audio.dart';
import 'package:music/composition.dart';
import 'package:music/music.dart';
import 'package:music/parser.dart';
import 'package:music_app/glue/env.dart';
import 'package:music_app/widgets/piano_roll_track.dart';
import 'package:soundfont_kit/soundfont_kit.dart';
import 'package:vision/glue/discovery_store.dart';
import 'package:vision/glue/runtime/local/dynamic/dynamic_local_reactive_runtime.dart';
import 'package:vision/glue/runtime/local/local_logger.dart';
import 'package:vision/glue/runtime/local/local_storage.dart';
import 'package:vision/glue/runtime/scope.dart';
import 'package:vision/widgets/vision_app.dart';

String source(String name) => File('glue/$name.glue').readAsStringSync();
Ir compileSource(String code) => musicParser
    .parse(code)
    .match((e) => throw FormatException(e.message), compile);

class _TrackCanvas extends TestRecordingCanvas {
  int rects = 0;
  int notes = 0;

  @override
  void drawRect(Rect rect, Paint paint) => rects++;

  @override
  void drawRRect(RRect rect, Paint paint) => notes++;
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

Future<DynamicLocalReactiveRuntime> _showPlayer(
  WidgetTester tester,
  OpenOutput open,
) async {
  final path = Directory.systemTemp.createTempSync('music-test-');
  final log = LocalLogger();
  late final LocalStorage storage;
  final discovery = DiscoveryStore();
  final host = (await tester.runAsync(() async {
    storage = LocalStorage(path: path, log: log);
    final runtime = DynamicLocalReactiveRuntime(
      codePath: Directory('glue').absolute.path,
      base: musicEnv(open: open),
      parser: musicParser,
      storage: storage,
      discoveryStore: discovery,
      log: log,
    );
    // The local runtime notifies listeners after registering the modules.
    final loaded = Completer<void>();
    runtime.addListener(loaded.complete);
    await loaded.future.timeout(const Duration(seconds: 10));
    runtime.removeListener(loaded.complete);
    return runtime;
  }))!;
  addTearDown(() async {
    host.dispose();
    discovery.dispose();
    await storage.dispose();
    path.deleteSync(recursive: true);
  });
  await tester.pumpWidget(
    Scope(
      log: log,
      reactiveRuntime: host,
      child: const VisionApp(title: 'Music Glue'),
    ),
  );
  await tester.pump(const Duration(milliseconds: 1100));
  await tester.pumpAndSettle();
  return host;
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

  test('Sugar Plum keeps both celesta hands in time across the cadenza', () {
    final score = readComposition(source('fairy'));
    expect(score.title, 'Танец Феи Драже');
    expect((score.meter.beats, score.meter.unit), (2, 4));
    expect(score.parts, hasLength(15));
    expect(score.parts.take(2).map((part) => part.program), [8, 8]);
    expect(
      score.parts.expand((part) => part.voices).map((voice) => voice.length),
      everyElement(Rational.fromInt(56, 2)),
    );

    final midi = MidiReader.fromBytes(encodeMidi(score));
    expect(midi.usedChannels, hasLength(15));
    expect(midi.usedChannels, isNot(contains(9)));
    expect(midi.totalTicks, 56 * 2 * 960);
    // The cadenza starts on beat two of bar 32 and ends before the pickup.
    final runs = midi.tracks
        .skip(1)
        .take(2)
        .map(
          (track) => track.events
              .whereType<NoteOnEvent>()
              .where(
                (note) =>
                    !note.isNoteOff &&
                    note.absoluteTick >= 63 * 960 &&
                    note.absoluteTick < 79 * 960,
              )
              .map((note) => note.absoluteTick),
        );
    expect(runs.map((run) => run.length), [62, 62]);
    expect(runs.expand((run) => run).toSet(), hasLength(124));
    expect(
      TempoMap.fromMidiFile(midi)
          .tickToDuration(midi.totalTicks)
          .inMilliseconds,
      closeTo(score.duration.inMilliseconds, 1),
    );
  });

  testWidgets(
    'Glue menu selects scores, stops the previous output and renders all voices',
    (tester) async {
      final outputs = <_Output>[];
      await _showPlayer(tester, (score, asset) async {
        expect(asset, 'packages/music_app/sounds/studio.sf2');
        final result = _Output();
        outputs.add(result);
        return result;
      });
      Future<void> tap(String label) async {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await tap('Play');
      await tap('Jingle Bells');
      expect(find.text("Hedwig's Theme"), findsOneWidget);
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
      expect(find.byType(PianoRollTrack), findsNWidgets(8));
      await tap('Play');
      await tap('Вальс цветов');
      await tap('Танец Феи Драже');
      expect(outputs.last.closed, isTrue);
      expect(
        find.textContaining('2/4   ·   1:31   ·   15 tracks'),
        findsOneWidget,
      );
      expect(find.byType(PianoRollTrack), findsNWidgets(15));
      expect(find.text('Celesta I'), findsOneWidget);
      expect(find.text('Celesta II'), findsOneWidget);
      await tap('Play');
      expect(outputs.last.playing, isTrue);
      await tap('Танец Феи Драже');
      expect(find.text('Open MIDI…'), findsNothing);
      await tap("Hedwig's Theme");
      expect(outputs.last.closed, isTrue);
      expect(
        find.textContaining('87 BPM   ·   4/4   ·   5:03   ·   16 tracks'),
        findsOneWidget,
      );
      final tracks = find.byType(PianoRollTrack);
      expect(tracks, findsNWidgets(16));
      expect(
        find.descendant(of: tracks, matching: find.byType(Text)),
        findsNothing,
      );
      final painters = tester.widgetList<CustomPaint>(
        find.descendant(of: tracks, matching: find.byType(CustomPaint)),
      );
      var notes = 0;
      for (final widget in painters) {
        final canvas = _TrackCanvas();
        widget.painter!.paint(canvas, const Size(752, 44));
        expect(canvas.rects, greaterThan(1));
        notes += canvas.notes;
      }
      expect(notes, 12849);
      expect(find.text('Celesta'), findsOneWidget);
      await tap("Hedwig's Theme");
      await tap('Tidal Glass');
      expect(outputs.last.closed, isTrue);
      expect(find.textContaining('96 BPM'), findsOneWidget);
      expect(find.byType(PianoRollTrack), findsNWidgets(2));
      await tap('Tidal Glass');
      await tap('Jingle Bells');
      expect(find.byType(PianoRollTrack), findsNWidgets(7));
      await tap('Play');
      expect(outputs, hasLength(4));
      expect(outputs.last.playing, isTrue);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(outputs.last.closed, isTrue);
    },
  );

  testWidgets('Glue screen, transport, narrow layout and live score reload', (
    tester,
  ) async {
    final audio = _Output();
    final host = await _showPlayer(tester, (score, _) async => audio);
    expect(find.text('Jingle Bells'), findsOneWidget);
    expect(find.byType(PianoRollTrack), findsNWidgets(7));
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
    expect(
      host.tryRegisterModule((
        name: 'tidal',
        expr: compileSource(
          source('tidal').replaceFirst(':tempo 96', ':tempo 90'),
        ),
      )),
      isTrue,
    );
    await tester.pumpAndSettle();
    expect(audio.closed, isFalse);
    expect(find.text('Pause'), findsOneWidget);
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
    await _showPlayer(tester, (_, _) async {
      if (++attempts == 1) throw StateError('SoundFont unavailable');
      return _Output();
    });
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
    await _showPlayer(tester, (_, _) => loading.future);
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
