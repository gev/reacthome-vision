import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:music/music.dart';
import 'package:soundfont_kit/soundfont_kit.dart';

import 'soundfont.dart';

typedef OpenOutput = Future<ScoreOutput> Function(Score);
typedef MidiPicker = Future<String?> Function();

// Positions in quarter notes, independent of display width and playback tempo.
typedef RollNote = ({double start, double length, int key, int velocity});
typedef Lane = ({String name, bool percussion, List<RollNote> notes});

class Piece {
  Piece._(
    this.title,
    this.tempo,
    this.meter,
    this.duration,
    this.quarters,
    this.lanes,
    this.open,
  );

  final String title;
  final int tempo;
  final Meter meter;
  final Duration duration;
  final double quarters;
  final List<Lane> lanes;
  final Future<ScoreOutput> Function() open;

  factory Piece.fromScore(Score score, OpenOutput open) => Piece._(
    score.title,
    score.tempo,
    score.meter,
    score.duration,
    score.length.toDouble() * 4,
    [
      for (final part in score.parts)
        (
          name: part.name,
          percussion: part.percussion,
          notes: [
            for (final (:start, :step) in part.phrase.timeline)
              for (final pitch in step.pitches)
                (
                  start: start.toDouble() * 4,
                  length: step.length.toDouble() * 4,
                  key: pitch.key,
                  velocity: step.velocity,
                ),
          ],
        ),
    ],
    () => open(score),
  );

  static Future<Piece> readMidi(String path) async {
    final file = File(path);
    final bytes = await file.readAsBytes();
    final name = file.uri.pathSegments.last.replaceFirst(
      RegExp(r'\.midi?$', caseSensitive: false),
      '',
    );
    return compute(_parseMidi, (name, bytes));
  }

  // Keep the original file for playback. Collapsing overlapping notes into
  // sequential Glue steps would change both their onset and their duration.
  static Piece _parseMidi((String, Uint8List) input) {
    final (name, bytes) = input;
    final file = MidiReader.fromBytes(bytes);
    if (file.format > 1 ||
        file.header.isSmpte ||
        file.ticksPerQuarterNote <= 0) {
      throw const FormatException(
        'Expected a type 0 or 1 MIDI file with PPQ timing',
      );
    }
    final ppq = file.ticksPerQuarterNote;
    final timeline = MidiTimeline.fromMidiFile(file);
    final map = timeline.tempoMap;
    final sig = timeline.events
        .map((e) => e.event)
        .whereType<TimeSignatureEvent>()
        .firstOrNull;
    final meter = sig == null
        ? Meter.common
        : Meter(sig.numerator, sig.denominator);
    final lanes = <Lane>[];
    for (final channel in file.usedChannels.toList()..sort()) {
      final notes = timeline.getNotesForChannel(channel);
      if (notes.isEmpty) continue;
      final track = file.tracks.firstWhere(
        (t) => t.usedChannels.contains(channel),
      );
      final program =
          track.events
              .whereType<ProgramChangeEvent>()
              .where((e) => e.channel == channel)
              .firstOrNull
              ?.program ??
          0;
      final label = track.name?.trim();
      lanes.add((
        name:
            track.usedChannels.length == 1 && label != null && label.isNotEmpty
            ? label
            : channel == 9
            ? 'Drums'
            : GeneralMidi.getProgramName(program),
        percussion: channel == 9,
        notes: [
          for (final n in notes)
            (
              start: map.durationToTick(n.start) / ppq,
              length:
                  (map.durationToTick(n.end) - map.durationToTick(n.start)) /
                  ppq,
              key: n.note,
              velocity: n.velocity,
            ),
        ],
      ));
    }
    if (lanes.isEmpty || file.totalTicks == 0) {
      throw const FormatException('The MIDI file has no playable notes');
    }
    return Piece._(
      name,
      map.getBpmAtTick(0).round(),
      meter,
      map.tickToDuration(file.totalTicks),
      file.totalTicks / ppq,
      lanes,
      () => SoundFontOutput.openMidi(file),
    );
  }
}
