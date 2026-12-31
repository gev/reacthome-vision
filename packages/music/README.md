# music

The Dart library separates composition from playback. Import `package:music/music.dart` for the model and `encodeMidi`, `package:music/module.dart` for `scoreModule`, and `package:music/composition.dart` for `readComposition`.

The CLI evaluates one standalone Glue module exporting a score named `piece`. The app imports the same module. See the [complete example](../apps/music/glue/composition.glue).

```lisp
(module composition
    (export piece)
    (def motif (phrase
        (chord :pitches ("D4" "F4" "A4") :length "1/4")
        (rest :length "1/8")
        (note :pitch "E4" :length "1/8" :velocity 74)))
    (def piece (score :title "Two gestures" :tempo 96
        :parts ((part :name "Keys" :program 4
            :phrase (phrase motif (transpose :phrase motif :semitones 2)))))))
```

- A length is a fraction of a whole note such as `"3/8"` or a positive integer. The score uses exact rational time. Tempo is in quarter notes per minute.
- Pitch names use scientific pitch notation with optional `#` or `b`. C4 is MIDI key 60. Velocity runs from 1 through 127 and defaults to 88.
- `phrase` concatenates notes, chords, rests and other phrases. `retrograde` reverses the order of steps. `(augment :phrase motif :factor "3/2")` scales every duration.
- Parts begin together. The longest part determines the score length. Programs are zero-based, from 0 to 127.
- MIDI export writes type 1 at 960 ticks per quarter note. It reserves channel 10 for percussion and accepts up to 15 melodic parts. The writer rounds absolute event times and rejects notes that collapse to zero ticks.
