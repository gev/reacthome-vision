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
- Parts begin together. The longest part determines the score length. Programs are zero-based, from 0 to 127. Use `:pan` from 0 (left) to 127 (right), centered at 64.
- Use `:percussion true` to route a part to the standard kit. Percussion parts share a channel and keep separate tracks. Each pitch selects a drum. Leave program and pan at their defaults on those tracks.
- MIDI export writes type 1 at 960 ticks per quarter note. It reserves channel 10 for percussion and accepts up to 15 melodic parts. The writer rounds absolute event times and rejects notes that collapse to zero ticks.
