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

Press **Play** to hear all seven parts. **Pause** keeps the position. **Stop** returns to the start.

Edit [composition.glue](../../packages/apps/music/glue/composition.glue) and save it. Try changing the tempo from 150 to 120. The 25 bars now take 50 seconds. Play the revised score from the start. The layout and buttons are in [main.glue](../../packages/apps/music/glue/main.glue).

The launcher sets `GLUE_PATH` to the shared source directory. In this development mode, the macOS app checks the folder for edits every 350 ms. Override it with an absolute path to another directory with a `main.glue`. To test the packaged sources, launch with `flutter run -d macos` from `apps/music/macos` with `GLUE_PATH` unset.

## Export and verify

From the repository root, after resolving dependencies, run

```sh
dart packages/music/bin/export.dart packages/apps/music/glue/composition.glue /tmp/jingle-bells.mid
(cd packages/music && flutter test)
(cd packages/apps/music && flutter test)
```

The melody follows [Jingle, Bells, The Blue Book of Favorite Songs (Hall & McCreary, 1928), page 120](https://singpraises.net/collections/en/blue-book-of-favorite-songs/162778/jingle-bells?edition=1928). This instrumental arrangement opens with the refrain in G, gives the verse to the celesta, and lifts the final refrain into A. The earlier [Tidal Glass](../../packages/apps/music/example/tidal-glass.glue) example is also available for export.

The bundled SoundFont supplies the sleigh bells and kit. The MIDI file carries program numbers. Its sound depends on the bank or instruments in the receiving application.

See [Sprint 1](SPRINT.md) for the manual playback checks and further work.
