import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:music/composition.dart';
import 'package:music/music.dart';
import 'package:soundfont_kit/soundfont_kit.dart';

void main() {
  test('studio bank contains the bell and orchestral presets', () async {
    final bank = await SoundFontFile.fromBytes(
      await File('sounds/studio.sf2').readAsBytes(),
    );
    expect(bank.presets.map((p) => (p.bank, p.program)), [
      (0, 4),
      (0, 8),
      (0, 10),
      (0, 32),
      (0, 45),
      (128, 0),
      (0, 46),
      (0, 48),
      (0, 60),
      (0, 71),
      (0, 73),
      (0, 40),
      (0, 41),
      (0, 42),
      (0, 43),
      (0, 47),
      (0, 56),
      (0, 57),
      (0, 58),
      (0, 59),
      (0, 68),
      (0, 70),
      (0, 116),
    ]);
    expect(bank.samples, hasLength(88));
    for (final sample in bank.samples) {
      final audio = await bank.getSampleBytes(sample);
      expect(audio.length, greaterThan(1000));
      expect(audio.any((v) => v != 0), isTrue);
    }
  });

  test('Hedwig uses available presets and percussion sounds', () async {
    final bank = await SoundFontFile.fromBytes(
      await File('sounds/studio.sf2').readAsBytes(),
    );
    final score = readComposition(
      await File('glue/hedwig.glue').readAsString(),
    );
    expect(score.title, "Hedwig's Theme");
    expect(score.parts.first.voices.length, greaterThan(1));
    expect(score.duration.inMilliseconds, 302807);
    final midi = MidiReader.fromBytes(encodeMidi(score));
    final events = midi.tracks.expand((t) => t.events);
    final notes = events.whereType<NoteOnEvent>().where((e) => !e.isNoteOff);
    expect(notes, hasLength(12849));
    expect(midi.usedChannels, hasLength(16));
    final tempos = TempoMap.fromMidiFile(midi);
    expect(tempos.tempoChanges.map((e) => e.tick), [
      0,
      128640,
      130560,
      487680,
      513600,
      579840,
      592800,
    ]);
    expect(tempos.tickToDuration(midi.totalTicks).inMilliseconds, 302807);
    expect(events.whereType<ProgramChangeEvent>().first.program, 8);
    for (final change in events.whereType<ProgramChangeEvent>()) {
      expect(bank.findPreset(bank: 0, program: change.program), isNotNull);
    }
    final kit = bank.findPreset(bank: 128, program: 0)!;
    final drums = bank.instruments[kit.zones.single.instrumentID!];
    final keys = notes.where((e) => e.channel == 9).map((e) => e.note).toSet();
    for (final key in keys) {
      expect(
        drums.zones.any((z) => z.keyRangeMin <= key && key <= z.keyRangeMax),
        isTrue,
        reason: 'Missing drum $key',
      );
    }
  });
}
