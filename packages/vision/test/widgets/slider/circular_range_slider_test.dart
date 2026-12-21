import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:glue/env.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue/runtime.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vision/glue/lib/widgets/slider/circular_slider.dart';
import 'package:vision/widgets/slider/circular_range_slider.dart';
import 'package:vision/widgets/value_control.dart';

const _startAngle = -math.pi * 1.25;
const _endAngle = math.pi * 0.25;
const _sweep = _endAngle - _startAngle;

Offset _pointOnArc(Offset center, double value) =>
    center + Offset.fromDirection(_startAngle + _sweep * value, 88);

void main() {
  testWidgets('paints the selected arc and drags each endpoint independently', (
    tester,
  ) async {
    var values = (start: 15.0, end: 25.0);
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: StatefulBuilder(
            builder: (context, setState) => CircularRangeSlider(
              values: values,
              min: 10,
              max: 30,
              diameter: 200,
              trimEmptySpace: true,
              activeColor: Colors.blue,
              inactiveColor: Colors.blueGrey,
              onChanged: (next) => setState(() => values = next),
            ),
          ),
        ),
      ),
    );

    final slider = find.byType(CircularRangeSlider);
    final paint = find.descendant(
      of: slider,
      matching: find.byType(CustomPaint),
    );
    final dial = tester.getRect(paint);
    expect(tester.getSize(paint), const Size.square(200));
    expect(tester.getSize(slider).height, lessThan(dial.height));
    expect(
      paint,
      paints
        ..arc(
          startAngle: _startAngle,
          sweepAngle: _sweep,
          color: Colors.blueGrey,
        )
        ..arc(
          startAngle: _startAngle + _sweep * 0.25,
          sweepAngle: _sweep * 0.5,
          color: Colors.blue,
          strokeWidth: 24,
          strokeCap: StrokeCap.round,
        ),
    );

    Offset point(double value) => _pointOnArc(dial.center, value);
    await tester.tapAt(point(0.1));
    expect(values, (start: 15, end: 25));

    final low = await tester.startGesture(point(0.25));
    await tester.pump(sliderTouchHoldDuration);
    await low.moveTo(point(0.1));
    await tester.pump();
    expect(values.start, closeTo(12, 0.001));
    expect(values.end, 25);

    // Continue past the middle of the dial's open segment.
    await low.moveTo(point(-0.05));
    await low.moveTo(point(-0.24));
    await tester.pump();
    expect(values, (start: 10, end: 25));
    await low.up();
    await tester.pumpAndSettle();

    final high = await tester.startGesture(point(0.75));
    await tester.pump(sliderTouchHoldDuration);
    await high.moveTo(point(0.9));
    await tester.pump();
    expect(values.start, 10);
    expect(values.end, closeTo(28, 0.001));
    await high.up();
    await tester.pumpAndSettle();
  });

  testWidgets('transparent track only responds along the selected arc', (
    tester,
  ) async {
    final changes = <SliderRange>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: CircularRangeSlider(
            values: (start: 0.25, end: 0.75),
            diameter: 200,
            inactiveColor: Colors.transparent,
            onChanged: changes.add,
          ),
        ),
      ),
    );

    final center = tester.getCenter(find.byType(CircularRangeSlider));
    final outside = await tester.startGesture(_pointOnArc(center, 0.1));
    await tester.pump(sliderTouchHoldDuration);
    await outside.up();
    expect(changes, isEmpty);

    final inside = await tester.startGesture(_pointOnArc(center, 0.65));
    await tester.pump(sliderTouchHoldDuration);
    await inside.up();
    expect(changes.single.start, 0.25);
    expect(changes.single.end, closeTo(0.65, 0.001));
    await tester.pumpAndSettle();
  });

  test('Glue sends both circular range endpoints in order', () {
    Ir? received;
    final result = runEval(
      apply(circularRangeSlider, [
        IrObject({
          'start': IrFloat(0.25),
          'end': IrFloat(0.75),
          'reference-value': IrFloat(0.5),
          'trim-empty-space': IrBool(true),
          'on-changed': IrNativeFunc((value) {
            received = value;
            return Eval.pure(value);
          }),
        }),
      ]),
      Runtime.initial(emptyEnv()),
    );
    final slider = result.match(
      (error) => throw StateError('$error'),
      (success) => to<CircularRangeSlider>(success.$1)!,
    );
    expect(slider.values, (start: 0.25, end: 0.75));
    expect(slider.referenceValue, 0.5);
    expect(slider.trimEmptySpace, isTrue);
    slider.onChanged!((start: 0.3, end: 0.8));
    expect(received, IrList([IrFloat(0.3), IrFloat(0.8)]));
  });
}
