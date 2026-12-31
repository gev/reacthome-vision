import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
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
    ]);
    expect(bank.samples, hasLength(40));
    for (final sample in bank.samples) {
      final audio = await bank.getSampleBytes(sample);
      expect(audio.length, greaterThan(1000));
      expect(audio.any((v) => v != 0), isTrue);
    }
  });
}
