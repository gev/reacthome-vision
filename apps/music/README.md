# Music Glue

The screen and all four editable scores live in Glue. The same score drives the preview, the SoundFont player and the MIDI exporter.

| Layer | Responsibility |
| --- | --- |
| [music](../../packages/music) | Score model, MIDI writer, SoundFont playback and Glue bindings |
| [music_app](../../packages/apps/music) | Vision bootstrap, Glue screens, scores and instrument bank |
| [music_macos](macos) | macOS window, plugin registration and launch script |

## Run

Use the Flutter SDK for this workspace and Xcode. From the repository root run

```sh
flutter pub get
apps/music/macos/run.sh
```

Click the title to switch between **Jingle Bells**, **Вальс цветов**, **Hedwig’s Theme** and **Tidal Glass**.

Press **Play** to hear the selected piece. **Pause** keeps the position. **Stop** returns to the start.

Edit [composition.glue](../../packages/apps/music/glue/composition.glue) and save it. Try changing the tempo from 150 to 120. The 25 bars now take 50 seconds. Play the revised score from the start. The layout and transport are in [editor.glue](../../packages/apps/music/glue/editor.glue). Edit [selector.glue](../../packages/apps/music/glue/selector.glue) for the title menu and [roll.glue](../../packages/apps/music/glue/roll.glue) for track colors, spacing and note rendering.

The launcher sets `GLUE_PATH` to the shared source directory. Vision watches that directory for changes to Glue modules. Override it with an absolute path to another directory with a `main.glue`. To test the packaged sources, launch with `flutter run -d macos` from `apps/music/macos` with `GLUE_PATH` unset.

## Export and verify

From the repository root, after resolving dependencies, run

```sh
dart packages/music/bin/export.dart packages/apps/music/glue/composition.glue /tmp/jingle-bells.mid
dart packages/music/bin/export.dart packages/apps/music/glue/flowers.glue /tmp/flowers.mid
(cd packages/music && flutter test)
(cd packages/apps/music && flutter test)
```

The melody follows [Jingle, Bells, The Blue Book of Favorite Songs (Hall & McCreary, 1928), page 120](https://singpraises.net/collections/en/blue-book-of-favorite-songs/162778/jingle-bells?edition=1928). This instrumental arrangement opens with the refrain in G, gives the verse to the celesta, and lifts the final refrain into A. [Tidal Glass](../../packages/apps/music/glue/tidal.glue) has two parts.

[Вальс цветов](../../packages/apps/music/glue/flowers.glue) is an eight-part arrangement of Tchaikovsky’s *Valse des fleurs*, Op. 71a, III. The source is [the composer’s piano arrangement, P. Jurgenson, 1892, pp. 28–37](https://s9.imslp.org/files/imglnks/usimg/f/f1/IMSLP57454-PMLP03607-Tchaikovsky_op71_Nutcracker_%28pf%29.pdf#page=28). The Glue version uses a steady 156 BPM in 3/4, two harp lines, simplified accompaniment and a concert ending.

[Hedwig’s Theme](../../packages/apps/music/glue/hedwig.glue) by John Williams is a symbolic transcription of the supplied arrangement by Carlo Prato (cprato.com). Its 16 parts group voices by instrument. The score starts at 87 BPM and includes six tempo changes, instrument changes and volume automation.

The bundled SoundFont supplies the orchestral instruments, sleigh bells and kit. The MIDI file carries program numbers. Its sound depends on the bank or instruments in the receiving application.

See [Sprint 1](SPRINT.md) for the manual playback checks and further work.
