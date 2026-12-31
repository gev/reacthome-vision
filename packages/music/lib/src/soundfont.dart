import 'dart:async';
import 'dart:io';

import 'package:flutter_soloud/flutter_soloud.dart';
import 'package:music/music.dart';
import 'package:soundfont_kit/soundfont_kit.dart';

/// One score per output. Outputs share the process-wide SoLoud engine.
abstract interface class ScoreOutput {
  bool get playing;
  bool get paused;
  Duration get position;
  Duration get duration;
  Stream<void> get changes;
  Future<void> play();
  Future<void> pause();
  Future<void> stop();
  Future<void> seek(Duration target);
  Future<void> dispose();
}

final class SoundFontOutput implements ScoreOutput {
  SoundFontOutput._(this._midi);
  final MidiPlayer _midi;

  static Future<void>? _initializing;

  static Future<void> _ensureEngine() {
    if (SoLoud.instance.isInitialized) return Future.value();
    return _initializing ??= SoLoud.instance
        .init(
          // MidiPlayer schedules relative to the engine clock, which advances
          // in mix blocks. Keep a block near 6 ms at 44.1 kHz.
          bufferSize: 256,
          renderAheadFrames: 1024,
          devicePeriodFrames: 256,
        )
        .whenComplete(() => _initializing = null);
  }

  static Future<ScoreOutput> open(Score score, String asset) async {
    final file = MidiReader.fromBytes(encodeMidi(score));
    final path = Platform.environment['MUSIC_SOUNDFONT'];
    final bank = path == null || path.isEmpty
        ? await SoundFontFile.fromAsset(asset)
        : await SoundFontFile.fromFile(path);
    await _ensureEngine();
    // The first timer tick also starts the notes at position zero.
    final midi = MidiPlayer(player: bank.createPlayer())
      ..scheduleIntervalMs = 5;
    final output = SoundFontOutput._(midi);
    try {
      await output._midi.load(file);
      // The default timeline trims trailing silence over four seconds.
      // Keep rests up to the explicit end of the score, with looping off.
      output._midi.loopEnd = output._midi.timeline!.tempoMap.tickToDuration(
        file.totalTicks,
      );
      return output;
    } catch (_) {
      await output.dispose();
      rethrow;
    }
  }

  @override
  bool get playing => _midi.isPlaying;
  @override
  bool get paused => _midi.isPaused;
  @override
  Duration get position => _midi.position;
  @override
  Duration get duration => _midi.loopEnd ?? _midi.duration;
  @override
  Stream<void> get changes => _midi.eventStream
      .where((event) => event.type == MidiPlaybackEventType.stateChange)
      .map((_) {});

  @override
  Future<void> play() async {
    if (playing) return;
    if (position >= duration) await stop();
    if (paused) await _midi.seek(position);
    // Pause and seek release voices. Re-enter any notes crossing the boundary.
    final from = position;
    if (from > Duration.zero) {
      for (final channel in _midi.usedChannels) {
        for (final note in _midi.getChannelNotes(channel)) {
          if (note.start < from && note.end > from) {
            await _midi.noteOn(note.note, note.velocity, channel: channel);
          }
        }
      }
    }
    await _midi.play();
  }

  @override
  Future<void> pause() => _midi.pause();
  @override
  Future<void> stop() => _midi.stop();
  @override
  Future<void> seek(Duration target) async {
    final resume = playing;
    if (resume) await pause();
    if (target >= duration) return stop();
    await _midi.seek(target);
    if (resume) await play();
  }

  @override
  Future<void> dispose() async {
    try {
      await _midi.dispose();
    } finally {
      await _midi.player.dispose();
    }
  }
}
