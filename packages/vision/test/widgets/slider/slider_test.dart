import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vision/widgets/slider/circular_slider.dart';
import 'package:vision/widgets/slider/horizontal_slider.dart';
import 'package:vision/widgets/slider/vertical_slider.dart';

void main() {
  final factories = <String, Widget Function(double, ValueChanged<double>?)>{
    'horizontal': (value, onChanged) =>
        HorizontalSlider(value: value, min: 10, max: 30, onChanged: onChanged),
    'vertical': (value, onChanged) =>
        VerticalSlider(value: value, min: 10, max: 30, onChanged: onChanged),
    'circular': (value, onChanged) => CircularSlider(
      value: value,
      min: 10,
      max: 30,
      diameter: 200,
      onChanged: onChanged,
    ),
  };

  for (final entry in factories.entries) {
    testWidgets('${entry.key} maps input and disposes during interaction', (
      tester,
    ) async {
      var value = 10.0;
      late StateSetter update;
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: StatefulBuilder(
              builder: (context, setState) {
                update = setState;
                return entry.value(value, (next) => update(() => value = next));
              },
            ),
          ),
        ),
      );
      final track = find.byType(CustomPaint).last;
      final rect = tester.getRect(track);
      final position = entry.key == 'circular'
          ? Offset(rect.center.dx, rect.top + 10)
          : rect.center;
      final gesture = await tester.startGesture(position);
      await tester.pump(const Duration(milliseconds: 50));
      expect(value, closeTo(20, 0.001));
      // Removing an actively animating track must dispose its ticker.
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('${entry.key} supports disabled tracks', (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: Center(child: entry.value(20, null))),
      );
      expect(
        find.descendant(
          of: find.byType(entry.value(20, null).runtimeType),
          matching: find.byType(RawGestureDetector),
        ),
        findsNothing,
      );
      await tester.tap(find.byType(CustomPaint).last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  for (final axis in Axis.values) {
    testWidgets('$axis preserves relative dragging without jump to tap', (
      tester,
    ) async {
      var value = 0.5;
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: StatefulBuilder(
              builder: (context, setState) {
                void onChanged(double next) => setState(() => value = next);
                return axis == Axis.horizontal
                    ? HorizontalSlider(
                        value: value,
                        width: 250,
                        height: 250,
                        jumpToTap: false,
                        onChanged: onChanged,
                      )
                    : VerticalSlider(
                        value: value,
                        width: 250,
                        height: 250,
                        jumpToTap: false,
                        onChanged: onChanged,
                      );
              },
            ),
          ),
        ),
      );
      final rect = tester.getRect(find.byType(CustomPaint).last);
      final start = axis == Axis.horizontal
          ? Offset(rect.left + 25, rect.center.dy)
          : Offset(rect.center.dx, rect.bottom - 25);
      final gesture = await tester.startGesture(start);
      await tester.pump();
      expect(value, 0.5);
      await gesture.moveBy(
        axis == Axis.horizontal ? const Offset(50, 0) : const Offset(0, -50),
      );
      await tester.pump();
      expect(value, closeTo(0.7, 0.001));
      await gesture.up();
      await tester.pumpAndSettle();
    });
  }
}
