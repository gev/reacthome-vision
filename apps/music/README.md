# Music Glue

The score and screen live in Glue. The same score drives the preview, the SoundFont player and the MIDI exporter.

| Layer | Responsibility |
| --- | --- |
| [music](../../packages/music) | Dart score model, Glue vocabulary and MIDI writer |
| [music_app](../../packages/apps/music) | Shared Flutter app, Glue screen, example, preview and audio |
| [music_macos](macos) | macOS window, plugin registration and launch script |

## Run

Use the Flutter SDK for this workspace and Xcode. From the repository root run

```sh
flutter pub get
apps/music/macos/run.sh
```

Press **Play** to hear the two parts. **Pause** keeps the position. **Stop** returns to the start. The other two controls jump four quarter notes.

Edit [composition.glue](../../packages/apps/music/glue/composition.glue) and save it. Try changing the tempo from 96 to 120. The four bars now take eight seconds. Play the revised score from the start. The layout and buttons are in [main.glue](../../packages/apps/music/glue/main.glue).

The launcher sets `GLUE_PATH` to the shared source directory. In this development mode, the macOS app checks the folder for edits every 350 ms. Override it with an absolute path to another directory with a `main.glue`. To test the packaged sources, launch with `flutter run -d macos` from `apps/music/macos` with `GLUE_PATH` unset.

## Export and verify

From the repository root, after resolving dependencies, run

```sh
dart packages/music/bin/export.dart packages/apps/music/glue/composition.glue /tmp/tidal-glass.mid
(cd packages/music && flutter test)
(cd packages/apps/music && flutter test)
```

The example is a four-bar original score. The MIDI file carries program numbers. Its sound depends on the bank or instruments in the receiving application.

See [Sprint 1](SPRINT.md) for the manual playback checks and further work.
