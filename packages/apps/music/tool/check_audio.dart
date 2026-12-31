import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_soloud/flutter_soloud.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music/audio.dart';
import 'package:music/composition.dart';

/// Opt-in integration check for a desktop with an audio device.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('SoundFont opens the score and restores voices after seeking', () async {
    final path = Platform.environment['MUSIC_SOUNDFONT'];
    if (path == null || path.isEmpty) {
      fail('Set MUSIC_SOUNDFONT to the absolute path of sounds/studio.sf2');
    }
    // The test runner has no native path_provider plugin. Only replace its
    // temporary directory. The bank, sequencer and SoLoud mixer are real.
    final temp = Directory.systemTemp.createTempSync('music-engine-');
    addTearDown(() => temp.deleteSync(recursive: true));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async {
            if (call.method == 'getTemporaryDirectory') return temp.path;
            throw MissingPluginException(call.method);
          },
        );

    final score = readComposition(
      File('glue/composition.glue').readAsStringSync(),
    );
    final output = await SoundFontOutput.open(
      score,
      'packages/music_app/sounds/studio.sf2',
    );
    final engine = SoLoud.instance;
    engine.setGlobalVolume(0);
    try {
      expect(output.duration, const Duration(seconds: 40));
      await output.play();
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(output.playing, isTrue);
      expect(output.position, greaterThan(Duration.zero));
      expect(engine.getActiveVoiceCount(), greaterThanOrEqualTo(4));

      await output.pause();
      expect(output.paused, isTrue);
      await output.seek(const Duration(milliseconds: 2100));
      await output.play();
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(engine.getActiveVoiceCount(), greaterThanOrEqualTo(4));

      await output.stop();
      expect(output.position, Duration.zero);
      expect(output.playing, isFalse);
    } finally {
      await output.dispose();
      await engine.deinitAsync();
    }
  });
}
