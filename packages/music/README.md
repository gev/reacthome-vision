# music

The Dart library separates composition from playback. Import `package:music/music.dart` for the model and `encodeMidi`, `package:music/module.dart` for `scoreModule`, and `package:music/composition.dart` for `readComposition`.

The CLI and both local app loaders use `musicParser` from `package:music/parser.dart`. Bare pitches and ratios evaluate to Glue symbols, including inside pitch lists, function calls and definitions. Explicitly quoted symbols work too. Use strings for titles and part names.

The CLI evaluates one standalone Glue module with a single exported score or an explicit `piece` export. The app imports the same module. See the [complete example](../apps/music/glue/composition.glue).

```lisp
(module composition
    (export piece)
    (def motif (phrase
        (chord :pitches (D4 F4 A4) :length 1/4)
        (rest :length 1/8)
        (note :pitch E4 :length 1/8 :velocity 74)))
    (def piece (score :title "Two gestures" :tempo 96
        :parts ((part :name "Keys" :program 4
            :phrase (phrase motif (transpose :phrase motif :semitones 2)))))))
```

- The optional score field `:meter 3/4` sets the bar grid and MIDI time signature. It defaults to 4/4. The denominator must be a power of two.
- A length is a fraction of a whole note such as `3/8` or a positive integer. The score uses exact rational time. Tempo is in quarter notes per minute.
- Pitch symbols use uppercase scientific pitch notation with optional `#` or `b`. C4 is MIDI key 60. Velocity runs from 1 through 127 and defaults to 88.
- `phrase` concatenates notes, chords, rests and other phrases. `retrograde` reverses the order of steps. `(augment :phrase motif :factor 3/2)` scales every duration.
- For long phrases, `(line '((C4 1/8 72) (rest 1/8) ((E4 G4) 1/4 80)))` expands to the same steps as `note`, `rest` and `chord`. The last number is an optional velocity. All phrase transforms apply to a line.
- Use `:voices (list upper lower)` in place of `:phrase` for several simultaneous phrases on one instrument. Each starts at zero and the longest voice determines the part length.
- Each entry in `:tempos`, `:programs` or `:volume` pairs an absolute position in whole notes with an integer value. Positions must increase. For example, `:tempo 120 :tempos '((1/2 90) (2 120))` on a score slows down after two quarters and returns to 120 BPM at two whole notes. Program and volume changes belong to individual parts and use values from 0 to 127.
- Parts begin together. The longest part determines the score length. Programs are zero-based, from 0 to 127. Use `:pan` from 0 (left) to 127 (right), centered at 64.
- Use `:percussion true` to route a part to the standard kit. Percussion parts share a channel and keep separate tracks. Each pitch selects a drum. Leave program and pan at their defaults on those tracks.
- MIDI export writes type 1 at 960 ticks per quarter note. It reserves channel 10 for percussion and accepts up to 15 melodic parts. The writer rounds absolute event times and rejects notes that collapse to zero ticks.

## Audio in Flutter

Register `audioModule()` from `package:music/audio.dart` alongside `scoreModule`. In Glue, `(def studio (soundfont :asset "packages/music_app/sounds/studio.sf2"))` creates a function that maps a score to a player. The application supplies the asset path. `MUSIC_SOUNDFONT` can override it with a local file.

Given `(def audio (studio piece))`, use `(audio-play audio)`, `(audio-pause audio)`, `(audio-seek audio 2100)` in milliseconds and `(audio-stop audio)`. Play and seek open the output on demand. Use `(audio-load audio)` to prepare it in advance. Vision’s `listen` exposes `playing`, `paused`, `loading` and an optional `error`. The output is released when the last listener detaches. Without a listener, call `(audio-release audio)` explicitly.
