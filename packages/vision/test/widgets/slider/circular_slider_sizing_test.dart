import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vision/widgets/slider/circular_slider.dart';
import 'package:vision/widgets/value_control.dart';

Future<void> holdTrack(WidgetTester tester, Offset position) async {
  final gesture = await tester.startGesture(position);
  await tester.pump(sliderTouchHoldDuration);
  await gesture.up();
}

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
        await holdTrack(tester, Offset(rect.center.dx, rect.top + 10));
        await tester.pumpAndSettle();
        expect(value, closeTo(0.5, 0.0001));
      },
    );
  }

  testWidgets('the center and gap pass touches to the parent', (tester) async {
    final values = <double>[];
    var cardTaps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => cardTaps++,
            child: CircularSlider(
              value: 0,
              diameter: 240,
              onChanged: values.add,
            ),
          ),
        ),
      ),
    );
    final rect = tester.getRect(find.byType(CustomPaint).last);
    final gap = Offset(rect.center.dx, rect.bottom - 18);
    await tester.tapAt(rect.center);
    await tester.tapAt(gap);
    await tester.dragFrom(rect.center, const Offset(0, -100));
    expect(values, isEmpty);
    expect(cardTaps, 2);

    final topOfArc = Offset(rect.center.dx, rect.top + 18);
    final gesture = await tester.startGesture(topOfArc);
    await tester.pump(sliderTouchHoldDuration);
    expect(values.last, closeTo(0.5, 0.0001));

    await gesture.moveTo(rect.center + const Offset(36, 0));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(values.last, closeTo(5 / 6, 0.0001));
    expect(cardTaps, 2);
  });

  for (final (platform, diameter, touchWidth) in [
    (TargetPlatform.android, 160.0, 48.0),
    (TargetPlatform.iOS, 160.0, 44.0),
    (TargetPlatform.macOS, 160.0, 32.0),
    (TargetPlatform.android, 280.0, 56.0),
  ]) {
    testWidgets(
      'touch band is $touchWidth at diameter $diameter on $platform',
      (tester) async {
        final values = <double>[];
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(platform: platform),
            home: Center(
              child: CircularSlider(
                value: 0,
                diameter: diameter,
                thickness: 8,
                onChanged: values.add,
              ),
            ),
          ),
        );
        final top = tester.getRect(find.byType(CustomPaint).last).topCenter;
        await holdTrack(tester, top + Offset(0, touchWidth + 1));
        expect(values, isEmpty);
        await holdTrack(tester, top + Offset(0, touchWidth - 1));
        expect(values.last, closeTo(0.5, 0.0001));
      },
    );
  }

  testWidgets('focused stroke grows inward without changing trimmed bounds', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: CircularSlider(
            value: 0.5,
            diameter: 240,
            thickness: 20,
            focusedThickness: 32,
            trimEmptySpace: true,
            onChanged: (_) {},
          ),
        ),
      ),
    );
    final slider = find.byType(CircularSlider);
    final box = tester.getRect(slider);
    expect(box.height, closeTo(120 + 104 / math.sqrt2 + 16 + 1, 0.001));
    final gesture = await tester.startGesture(
      box.topCenter + const Offset(0, 2),
    );
    await tester.pump(sliderTouchHoldDuration);
    await tester.pumpAndSettle();
    expect(tester.getRect(slider), box);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.getRect(slider), box);
  });

  testWidgets('a transparent track segment does not accept taps', (
    tester,
  ) async {
    final values = <double>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: CircularSlider(
            value: 0.5,
            diameter: 240,
            inactiveColor: Colors.transparent,
            onChanged: values.add,
          ),
        ),
      ),
    );
    final center = tester.getCenter(find.byType(CircularSlider));
    await holdTrack(tester, center + const Offset(102, 0));
    expect(values, isEmpty);
    await holdTrack(tester, center - const Offset(102, 0));
    expect(values.last, closeTo(1 / 6, 0.0001));
  });

  testWidgets('trims the empty bottom without shrinking the dial', (
    tester,
  ) async {
    final values = <double>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: CircularSlider(
            value: 0,
            diameter: 240,
            trimEmptySpace: true,
            onChanged: values.add,
          ),
        ),
      ),
    );
    final box = tester.getRect(find.byType(CircularSlider));
    final dial = tester.getRect(find.byType(CustomPaint).last);
    expect(
      tester.getSize(find.byType(CustomPaint).last),
      const Size.square(240),
    );
    expect(dial.topLeft, box.topLeft);
    // A 24px stroke on a 240px dial has a 108px centerline radius.
    expect(box.height, closeTo(120 + 108 / math.sqrt2 + 12 + 1, 0.001));
    await holdTrack(tester, Offset(dial.center.dx, dial.top + 18));
    expect(values.last, closeTo(0.5, 0.0001));
  });

  for (final (start, end) in [
    (-163, 12),
    (17, 74),
    (141, 271),
    (330, 391),
    (-270, 90),
  ]) {
    testWidgets('side follows the visible arc from $start to $end degrees', (
      tester,
    ) async {
      const side = Key('side');
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 484,
              child:
                  CircularSlider(
                    value: 0.5,
                    diameter: 300,
                    thickness: 20,
                    focusedThickness: 32,
                    trimEmptySpace: true,
                    startAngle: start * math.pi / 180,
                    endAngle: end * math.pi / 180,
                  ).withSide(
                    side: const SizedBox.shrink(key: side),
                    spacing: 4,
                    bottomInset: 14,
                  ),
            ),
          ),
        ),
      );

      final dial = tester.getRect(find.byType(CustomPaint).last);
      final box = tester.getRect(find.byType(CircularSlider));
      final controls = tester.getRect(find.byKey(side));
      // Sampling whole degrees includes both endpoints and all cardinal extrema.
      Rect sampledBounds(double stroke) {
        Rect? result;
        for (var degree = start; degree <= end; degree++) {
          final point =
              dial.center +
              Offset.fromDirection(
                degree * math.pi / 180,
                (dial.width - stroke) / 2,
              );
          final cap = Rect.fromCircle(center: point, radius: stroke / 2);
          result = result?.expandToInclude(cap) ?? cap;
        }
        return result!;
      }

      final resting = sampledBounds(20);
      final focused = sampledBounds(32).inflate(1).intersect(dial);
      expect(dial.width, closeTo(240, 0.001));
      expect(box.top, closeTo(focused.top, 0.001));
      expect(box.bottom, closeTo(focused.bottom, 0.001));
      expect(box.left, closeTo(focused.left, 0.001));
      expect(box.right, closeTo(focused.right, 0.001));
      expect(controls.top, closeTo(resting.top, 0.001));
      expect(controls.bottom - 14, closeTo(resting.bottom, 0.001));
    });
  }

  for (final (rotation, trimmedSide) in [
    (math.pi / 2, 'left'),
    (math.pi, 'top'),
    (3 * math.pi / 2, 'right'),
  ]) {
    testWidgets('trims empty space on the $trimmedSide after rotation', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: CircularSlider(
              value: 0.5,
              diameter: 240,
              trimEmptySpace: true,
              startAngle: -math.pi * 1.25 + rotation,
              endAngle: math.pi * 0.25 + rotation,
            ),
          ),
        ),
      );
      final box = tester.getRect(find.byType(CircularSlider));
      final dial = tester.getRect(find.byType(CustomPaint).last);
      expect(dial.width, closeTo(240, 0.001));
      expect(dial.height, closeTo(240, 0.001));
      expect(box.left - dial.left > 0.001, trimmedSide == 'left');
      expect(box.top - dial.top > 0.001, trimmedSide == 'top');
      expect(dial.right - box.right > 0.001, trimmedSide == 'right');
      expect(box.bottom, closeTo(dial.bottom, 0.001));
    });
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
