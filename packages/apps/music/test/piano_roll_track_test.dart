import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glue/compile.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue/lib/bool.dart';
import 'package:glue/lib/builtin.dart';
import 'package:glue/module.dart';
import 'package:glue/parse.dart';
import 'package:glue/runtime.dart';
import 'package:glue_flutter_ui/ui.dart';
import 'package:music_app/glue/lib/widgets_module.dart';
import 'package:music_app/widgets/piano_roll_track.dart';

PianoRollTrack _track(String code) {
  final runtime = Runtime.initial(
    envFromModules([builtinModule, boolModule, uiCoreModule, widgetsModule]),
  );
  final ir = parseGlue(code)
      .match((e) => throw FormatException(e.message), compile);
  return runEval(eval(ir), runtime).match(
    (error) => throw FormatException(error.toString()),
    (result) => to<PianoRollTrack>(result.$1)!,
  );
}

void main() {
  const drums = '''
    (piano-roll-track :key 7 :color (rgb 0 0 1)
      :quarters 3 :beats 6 :unit 8 :percussion true
      :notes (list (:start 0 :length 0.5 :key 36 :velocity 100)
                   (:start 1 :length 1 :key 83 :velocity 64)))
  ''';

  test('piano-roll-track passes widget properties and notes through Glue', () {
    final widget = _track(drums);
    expect(widget.key, const ValueKey<Ir>(IrInteger(7)));
    expect(widget.color, const Color(0xff0000ff));
    expect((widget.quarters, widget.beats, widget.unit), (3.0, 6, 8));
    expect(widget.percussion, isTrue);
    expect(widget.notes, [
      (start: 0.0, length: 0.5, key: 36, velocity: 100),
      (start: 1.0, length: 1.0, key: 83, velocity: 64),
    ]);
  });

  test('invalid duration and pitch are rejected by the binding', () {
    expect(
      () => _track(drums.replaceFirst(':quarters 3', ':quarters 0')),
      throwsFormatException,
    );
    expect(
      () => _track(drums.replaceFirst(':key 83', ':key 128')),
      throwsFormatException,
    );
  });

  testWidgets('a silent 6/8 track draws just its background and grid', (
    tester,
  ) async {
    await tester.pumpWidget(
      _track('''
      (piano-roll-track :color (rgb 0 0 1) :percussion false
        :quarters 3 :beats 6 :unit 8 :notes '())
    '''),
    );
    final canvas = find.byType(CustomPaint);
    // Background, six beats, one bar line.
    expect(canvas, paintsExactlyCountTimes(#drawRect, 8));
    expect(canvas, paintsExactlyCountTimes(#drawRRect, 0));
  });
}
