import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vision/widgets/slider/circular_slider.dart';

void main() {
  for (final diameter in <double?>[null, 120, 500]) {
    testWidgets(
      'circular slider fits rectangular parent with diameter $diameter',
      (tester) async {
        double? value;
        await tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: SizedBox(
                width: 400,
                height: 240,
                child: CircularSlider(
                  value: 0,
                  diameter: diameter,
                  onChanged: (next) => value = next,
                ),
              ),
            ),
          ),
        );
        final rect = tester.getRect(find.byType(CustomPaint).last);
        final expected = diameter == 120 ? 120.0 : 240.0;
        expect(rect.size, Size.square(expected));
        expect(rect.center, tester.getCenter(find.byType(CircularSlider)));
        await tester.tapAt(Offset(rect.center.dx, rect.top + 10));
        await tester.pumpAndSettle();
        expect(value, closeTo(0.5, 0.0001));
      },
    );
  }

  testWidgets('circular slider uses its bounded dimension', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: SizedBox(
            width: 180,
            child: SingleChildScrollView(child: CircularSlider(value: 0)),
          ),
        ),
      ),
    );
    expect(
      tester.getSize(find.byType(CustomPaint).last),
      const Size.square(180),
    );
  });

  testWidgets('circular slider uses finite fallback without bounds', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: UnconstrainedBox(child: CircularSlider(value: 0)),
      ),
    );
    expect(
      tester.getSize(find.byType(CustomPaint).last),
      const Size.square(150),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('circular slider tolerates zero available size', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(child: SizedBox.shrink(child: CircularSlider(value: 0.5))),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
