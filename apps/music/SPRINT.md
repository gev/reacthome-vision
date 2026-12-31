# Music Glue · Sprint 1

## Goal

Edit a short piece in Glue, hear it in Flutter and open the same score as a MIDI file. The first runner is macOS, following the Vision 3D layout.

| Item | Owner in the workspace | Acceptance check |
| --- | --- | --- |
| M1 · Score | `packages/music` | Sequential phrases, simultaneous parts, rests and chords retain exact fractional lengths. |
| M2 · Glue | `packages/music` | Evaluate a reusable motif, variation and accompaniment with the workspace Glue runtime. Invalid input reports an evaluation error. |
| M3 · MIDI | `packages/music` | Export a tempo track and one track per part. Verify pitches, note boundaries, programs and duration with an independent reader. |
| M4 · Player | `packages/apps/music` | Use the same score for a static preview and SoundFont playback. Play, pause, resume, stop and seek. Release voices on score replacement. |
| M5 · Shell | `apps/music/macos` | Run via `./run.sh` with editable Glue or start with bundled sources. Keep the runner free of musical logic. |

## Progress

- [x] M1–M3. The Jingle Bells score uses pitch and duration symbols. Its seven tracks include independent sleigh bells and drums, and span 25 bars at 150 BPM (40 seconds).
- [x] M4. The Flutter tests cover transport, score replacement, a narrow screen and late loading. A separate native mixer check verifies that four voices return when resuming inside a chord.
- [x] M5. The macOS Flutter bundle includes both Glue modules and the bank. Editing the example file from 150 to 120 BPM changes the displayed duration to 50 seconds.
- [ ] M5. Complete the Xcode build and check the standalone window on a Mac.

## Exit check on a Mac

1. Launch the example, listen for the glockenspiel, celesta and sleigh bells and check pause, resume and stop.
2. While playing, edit the tempo in `composition.glue`. Confirm that playback stops, the preview updates and Play uses the new tempo.
3. Export the example and compare the MIDI playback with the app.

## Next

- Add and verify Linux, Windows, iOS and Android runners against the same score and bank.
- Add a Haskell interpreter with shared score fixtures, then notation, meter changes, expression and extra renderers.
- Defer the playhead, sounding-note highlights and synchronized scrolling.
