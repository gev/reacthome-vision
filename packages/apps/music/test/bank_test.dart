import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:soundfont_kit/soundfont_kit.dart';

void main() {
  test('studio bank contains playable keys and bass', () async {
    final bank = await SoundFontFile.fromBytes(
      await File('sounds/studio.sf2').readAsBytes(),
    );
    expect(bank.presets.map((p) => p.program), [4, 32]);
    expect(bank.samples, hasLength(2));
    for (final sample in bank.samples) {
      final audio = await bank.getSampleBytes(sample);
      expect(audio.length, 10400);
      expect(audio.any((v) => v != 0), isTrue);
    }
  });
}
