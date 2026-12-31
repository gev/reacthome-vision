import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue_flutter_ui/utils/widget_properties.dart';
import 'package:music_app/widgets/piano_roll_track.dart';

/// Creates a Flutter PianoRollTrack from the notes of one track.
final Ir pianoRollTrack = IrNativeFunc(pianoRollTrackImpl);

Eval<Ir> pianoRollTrackImpl(Ir props) =>
    _createPianoRollTrack(WidgetProperties(props));

Eval<Ir> _createPianoRollTrack(WidgetProperties properties) {
  final notes = properties.get('notes');
  final percussion = properties.getBool('percussion');
  final quarters = properties.getDouble('quarters');
  final beats = properties.getInt('beats');
  final unit = properties.getInt('unit');
  final color = properties.getColor('color');
  if (notes is! IrList || percussion == null || color == null) {
    return throwError(
      wrongArgumentType([
        'piano-roll-track requires :notes, :percussion and :color',
      ]),
    );
  }
  if (quarters == null ||
      !quarters.isFinite ||
      quarters <= 0 ||
      beats == null ||
      beats <= 0 ||
      unit == null ||
      unit <= 0) {
    return throwError(
      wrongArgumentType([
        'piano-roll-track requires positive :quarters, :beats and :unit',
      ]),
    );
  }

  final values = <RollNote>[];
  for (final item in notes.elements) {
    final note = _note(item);
    if (note == null) {
      return throwError(
        wrongArgumentType([
          'Invalid piano-roll-track note at index ${values.length}',
        ]),
      );
    }
    values.add(note);
  }
  final widget = PianoRollTrack(
    key: properties.key,
    notes: values,
    percussion: percussion,
    quarters: quarters,
    beats: beats,
    unit: unit,
    color: color,
  );
  return Eval.pure(IrNativeValue(Value(widget)));
}

RollNote? _note(Ir value) {
  if (value is! IrObject) return null;
  final p = value.properties;
  final start = toDouble(p['start']);
  final length = toDouble(p['length']);
  final key = toInt(p['key']);
  final velocity = toInt(p['velocity']);
  if (start == null || !start.isFinite || start < 0) return null;
  if (length == null || !length.isFinite || length <= 0) return null;
  if (key == null || key < 0 || key > 127) return null;
  if (velocity == null || velocity < 1 || velocity > 127) return null;
  return (start: start, length: length, key: key, velocity: velocity);
}
