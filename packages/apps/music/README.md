# music_app

`makeMusicApp()` provides the shared Flutter application. A platform shell initializes Flutter bindings and passes the returned widget to `runApp`. See the [macOS runner](../../../apps/music).

The `music.score` module supplies the score vocabulary. The `music.player` module exposes `(music-player :score piece :builder panel)`. The builder receives the title, tempo and duration summary, track names and static previews, status, button label and a command function. Commands are `toggle`, `stop`, `back` and `forward`.

The included `sounds/studio.sf2` uses two original synthesized waveforms with looping samples and volume envelopes. Bank 0 has Glass Keys on program 4 and Felt Bass on program 32. For more instruments, set `MUSIC_SOUNDFONT` to the absolute path of a compatible SF2 file before starting the runner.

The preview uses a shared time grid with four quarter notes per bar. The pitch range is scaled separately for each part. Playback opens the audio engine on first use and feeds the same MIDI bytes as the command-line exporter to `soundfont_kit`.

## Native audio check

On a desktop with an audio device, run the following command from this package with the original example in place.

```sh
MUSIC_SOUNDFONT="$PWD/sounds/studio.sf2" flutter test tool/check_audio.dart
```

This checks the native mixer with its volume set to zero, including the four simultaneous voices after resuming inside a chord. It leaves system volume unchanged.
