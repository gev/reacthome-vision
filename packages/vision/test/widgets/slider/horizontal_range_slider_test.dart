import 'package:flutter_test/flutter_test.dart';
import 'package:glue/env.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue/runtime.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vision/glue/lib/widgets/slider/horizontal_range_slider.dart';
import 'package:vision/widgets/slider/horizontal_range_slider.dart';
import 'package:vision/widgets/value_control.dart';

void main() {
  testWidgets('drags each handle independently', (tester) async {
    var values = (start: 15.0, end: 25.0);
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: StatefulBuilder(
            builder: (context, setState) => HorizontalRangeSlider(
              values: values,
              min: 10,
              max: 30,
              width: 300,
              thickness: 24,
              focusedThickness: 36,
              activeColor: Colors.blue,
              inactiveColor: Colors.blueGrey,
              onChanged: (next) => setState(() => values = next),
            ),
          ),
        ),
      ),
    );

    final paint = find.descendant(
      of: find.byType(HorizontalRangeSlider),
      matching: find.byType(CustomPaint),
    );
    final track = tester.getRect(paint);
    expect(track.size, const Size(300, 24));
    expect(
      paint,
      paints
        ..rrect(color: Colors.blueGrey)
        ..rect(rect: const Rect.fromLTWH(75, 0, 150, 24), color: Colors.blue),
    );

    final lower = Offset(track.left + 75, track.center.dy);
    await tester.tapAt(lower - const Offset(45, 0));
    expect(values, (start: 15, end: 25));

    final startGesture = await tester.startGesture(lower);
    await tester.pump(sliderTouchHoldDuration);
    await tester.pumpAndSettle();
    expect(tester.getSize(paint), const Size(300, 36));
    await startGesture.moveBy(const Offset(-45, 0));
    await tester.pump();
    expect(values.start, closeTo(12, 0.001));
    expect(values.end, 25);
    await startGesture.up();
    await tester.pumpAndSettle();

    final endGesture = await tester.startGesture(
      Offset(track.right - 75, track.center.dy),
    );
    await tester.pump(sliderTouchHoldDuration);
    await endGesture.moveBy(const Offset(45, 0));
    await tester.pump();
    expect(values.start, closeTo(12, 0.001));
    expect(values.end, closeTo(28, 0.001));
    await endGesture.moveTo(track.centerLeft);
    await tester.pump();
    expect(values.end, values.start);
    await endGesture.up();
    await tester.pumpAndSettle();

    final collapsed = await tester.startGesture(
      track.centerLeft + const Offset(30, 0),
    );
    await tester.pump(sliderTouchHoldDuration);
    await collapsed.moveBy(const Offset(45, 0));
    await tester.pump();
    expect(values.start, closeTo(12, 0.001));
    expect(values.end, closeTo(15, 0.001));
    await collapsed.up();
    await tester.pumpAndSettle();
  });

  test('Glue sends lower and upper values as a single numeric list', () {
    Ir? received;
    final result = runEval(
      apply(horizontalRangeSlider, [
        IrObject({
          'min': IrInteger(10),
          'max': IrInteger(30),
          'start': IrInteger(15),
          'end': IrInteger(25),
          'reference-value': IrInteger(20),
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
      (success) => to<HorizontalRangeSlider>(success.$1)!,
    );
    expect(slider.values, (start: 15, end: 25));
    expect(slider.referenceValue, 20);
    slider.onChanged!((start: 16, end: 24));
    expect(received, IrList([IrFloat(16), IrFloat(24)]));
  });
}
