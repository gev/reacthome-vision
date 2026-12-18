import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vision/widgets/slider/horizontal_slider.dart';
import 'package:vision/widgets/slider/vertical_slider.dart';
import 'package:vision/widgets/value_control.dart';

void main() {
  for (final axis in Axis.values) {
    Widget slider({
      double? width,
      double? height,
      ValueChanged<double>? onChanged,
    }) => axis == Axis.horizontal
        ? HorizontalSlider(
            value: 0,
            width: width,
            height: height,
            onChanged: onChanged,
          )
        : VerticalSlider(
            value: 0,
            width: width,
            height: height,
            onChanged: onChanged,
          );

    for (final dimensions in [
      (null, null),
      (120.0, null),
      (null, 80.0),
      (120.0, 80.0),
    ]) {
      testWidgets('$axis resolves omitted dimensions $dimensions', (
        tester,
      ) async {
        double? value;
        await tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: SizedBox(
                width: 400,
                height: 300,
                child: Align(
                  child: slider(
                    width: dimensions.$1,
                    height: dimensions.$2,
                    onChanged: (next) => value = next,
                  ),
                ),
              ),
            ),
          ),
        );
        final rect = tester.getRect(find.byType(CustomPaint).last);
        expect(rect.size, Size(dimensions.$1 ?? 400, dimensions.$2 ?? 300));
        final position = axis == Axis.horizontal
            ? Offset(rect.left + rect.width * 0.75, rect.center.dy)
            : Offset(rect.center.dx, rect.top + rect.height * 0.25);
        final gesture = await tester.startGesture(position);
        await tester.pump(sliderTouchHoldDuration);
        await gesture.up();
        await tester.pumpAndSettle();
        expect(value, closeTo(0.75, 0.0001));
      });
    }

    testWidgets(
      '$axis uses actual size when explicit dimensions are constrained',
      (tester) async {
        double? value;
        await tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: SizedBox(
                width: 100,
                height: 100,
                child: slider(
                  width: 250,
                  height: 250,
                  onChanged: (next) => value = next,
                ),
              ),
            ),
          ),
        );
        final center = tester.getCenter(find.byType(CustomPaint).last);
        final gesture = await tester.startGesture(center);
        await tester.pump(sliderTouchHoldDuration);
        await gesture.up();
        await tester.pumpAndSettle();
        expect(value, closeTo(0.5, 0.0001));
      },
    );

    testWidgets('$axis uses thickness across the track', (tester) async {
      final horizontal = axis == Axis.horizontal;
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: horizontal
                ? HorizontalSlider(
                    value: 0,
                    width: 180,
                    height: 40,
                    thickness: 24,
                    focusedThickness: 36,
                    onChanged: (_) {},
                  )
                : VerticalSlider(
                    value: 0,
                    width: 40,
                    height: 180,
                    thickness: 24,
                    focusedThickness: 36,
                    onChanged: (_) {},
                  ),
          ),
        ),
      );
      final track = find.byType(CustomPaint).last;
      expect(
        tester.getSize(track),
        horizontal ? const Size(180, 24) : const Size(24, 180),
      );
      final gesture = await tester.startGesture(tester.getCenter(track));
      await tester.pump(sliderTouchHoldDuration);
      await tester.pumpAndSettle();
      expect(
        tester.getSize(track),
        horizontal ? const Size(180, 36) : const Size(36, 180),
      );
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('$axis has finite fallback dimensions', (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: UnconstrainedBox(child: slider())),
      );
      final size = tester.getSize(find.byType(CustomPaint).last);
      expect(
        size,
        axis == Axis.horizontal ? const Size(250, 40) : const Size(40, 250),
      );
      expect(tester.takeException(), isNull);
    });
  }
}
