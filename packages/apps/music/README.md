# music_app

`makeMusicApp()` provides the shared Flutter application. A platform shell initializes Flutter bindings and passes the returned widget to `runApp`. See the [macOS runner](../../../apps/music).

The `music.score` module supplies the score vocabulary. The `music.player` module exposes `(music-player :score piece :builder panel)`. The builder receives the title, tempo and duration summary, track names and static previews, status, optional `error` message, button label and a command function. Commands are `toggle`, `stop`, `back` and `forward`.

The included `sounds/studio.sf2` provides 40 original synthesized samples. Bank 0 has electric piano (4), celesta (8), glockenspiel (10), acoustic bass (32), pizzicato strings (45), harp (46), strings (48), French horn (60), clarinet (71) and flute (73). Bank 128 has kick (36), side stick (37), clap (39), tambourine (54), triangle (81) and jingle bell (83). Sleigh bells and drums use separate tracks on MIDI channel 10. External players without an extended percussion kit may omit note 83. For more instruments, set `MUSIC_SOUNDFONT` to the absolute path of a compatible SF2 file before starting the runner.

Use `:alternatives (list waltz tidal)` to add choices to a `music-player`. The built-in screen shows `player.selector` as a title menu when available. Picking another piece stops the previous output and resets playback. The platform host can pass a file picker to `makeMusicApp` to enable **Open MIDI…**.

The preview uses a shared time grid based on the score meter. Imported type 0 and 1 MIDI files use one lane per active channel. The initial tempo and meter supply the summary and grid. The original MIDI events drive playback, including tempo changes. Opened files remain in the menu for the current session. The pitch range is scaled separately for each part. Playback opens the audio engine on first use and feeds the same MIDI bytes as the command-line exporter to `soundfont_kit`.

## Native audio check

On a desktop with an audio device, run the following command from this package with the Jingle Bells example in place.

```sh
MUSIC_SOUNDFONT="$PWD/sounds/studio.sf2" flutter test tool/check_audio.dart
```

This checks the native mixer with its volume set to zero, including at least four simultaneous voices after resuming inside a chord. It leaves system volume unchanged.
