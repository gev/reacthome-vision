# music_app

`makeMusicApp()` provides the shared Flutter application. A platform shell initializes Flutter bindings and passes the returned widget to `runApp`. See the [macOS runner](../../../apps/music).

Vision loads the same Glue modules from the application bundle or the directory in `GLUE_PATH`. Each piece is an ordinary module that exports a score. To add a piece, put its module in `glue/`, import it in [editor.glue](glue/editor.glue) and add the export to the `songs` list there.

- [main.glue](glue/main.glue) defines the application and its route.
- [editor.glue](glue/editor.glue) imports the scores, holds the selected index in `local-state` and connects the transport controls to `music.audio`. Changing the active score releases its player. Editing another score preserves playback.
- [selector.glue](glue/selector.glue) builds the menu from the score titles and writes the selected index.
- [roll.glue](glue/roll.glue) lays out the tracks and draws the grid and notes. Each note has a start and length in quarter notes, a MIDI key and a velocity. Glue computes the position, size, drum row and opacity. The background and grid use `Canvas.drawRect` and each note uses `Canvas.drawRRect`.

Playback opens the audio engine on first use and sends the score through the same in-memory MIDI encoder as the command-line exporter.

The included `sounds/studio.sf2` provides 88 original synthesized samples. Bank 0 has electric piano (4), celesta (8), glockenspiel (10), acoustic bass (32), violin, viola, cello and contrabass (40–43), pizzicato strings (45), harp (46), timpani (47), string ensemble (48), brass (56–60), oboe (68), bassoon (70), clarinet (71), flute (73) and taiko (116). Bank 128 has percussion keys 36, 37, 39, 46, 48, 49, 52, 54, 55, 57, 81, 83 and 84. Sleigh bells and drums use separate tracks on MIDI channel 10. External players without an extended percussion kit may omit note 83. For more instruments, set `MUSIC_SOUNDFONT` to the absolute path of a compatible SF2 file before starting the runner.

## Native audio check

On a desktop with an audio device, run the following command from this package with the Jingle Bells example in place.

```sh
MUSIC_SOUNDFONT="$PWD/sounds/studio.sf2" flutter test tool/check_audio.dart
```

This checks the native mixer with its volume set to zero, including at least four simultaneous voices after resuming inside a chord. It leaves system volume unchanged.
