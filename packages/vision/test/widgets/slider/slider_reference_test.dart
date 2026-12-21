import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vision/widgets/slider/circular_range_slider.dart';
import 'package:vision/widgets/slider/circular_slider.dart';
import 'package:vision/widgets/slider/horizontal_range_slider.dart';
import 'package:vision/widgets/slider/horizontal_slider.dart';
import 'package:vision/widgets/slider/vertical_slider.dart';
import 'package:vision/widgets/value_control.dart';

enum _Track {
  horizontal,
  vertical,
  circular;

  Offset point(double fraction) => switch (this) {
    horizontal => Offset(200 * fraction, 12),
    vertical => Offset(12, 200 * (1 - fraction)),
    circular =>
      const Offset(100, 100) +
          Offset.fromDirection(-math.pi * 1.25 + math.pi * 1.5 * fraction, 88),
  };
}

void main() {
  var crossingHaptics = 0;
  setUp(() {
    crossingHaptics = 0;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate' &&
          call.arguments == 'HapticFeedbackType.mediumImpact') {
        crossingHaptics++;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
  });

  final colors = ColorScheme.fromSeed(seedColor: const Color(0xff345678));
  final sliders = <String, (Widget, _Track)>{
    'horizontal': (
      HorizontalSlider(
        value: 15,
        min: 10,
        max: 30,
        referenceValue: 20,
        width: 200,
        thickness: 24,
        onChanged: (_) {},
      ),
      _Track.horizontal,
    ),
    'vertical': (
      VerticalSlider(
        value: 15,
        min: 10,
        max: 30,
        referenceValue: 20,
        height: 200,
        thickness: 24,
        onChanged: (_) {},
      ),
      _Track.vertical,
    ),
    'circular': (
      CircularSlider(
        value: 15,
        min: 10,
        max: 30,
        referenceValue: 20,
        diameter: 200,
        onChanged: (_) {},
      ),
      _Track.circular,
    ),
    'horizontal range': (
      HorizontalRangeSlider(
        values: const (start: 15, end: 29),
        min: 10,
        max: 30,
        referenceValue: 20,
        width: 200,
        thickness: 24,
        onChanged: (_) {},
      ),
      _Track.horizontal,
    ),
    'circular range': (
      CircularRangeSlider(
        values: const (start: 15, end: 29),
        min: 10,
        max: 30,
        referenceValue: 20,
        diameter: 200,
        onChanged: (_) {},
      ),
      _Track.circular,
    ),
  };

  for (final entry in sliders.entries) {
    testWidgets('${entry.key} marks the reference and vibrates on crossing', (
      tester,
    ) async {
      final (slider, track) = entry.value;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(colorScheme: colors),
          home: Center(child: slider),
        ),
      );
      final paint = find.descendant(
        of: find.byWidget(slider),
        matching: find.byType(CustomPaint),
      );
      final marker = track.point(0.5);
      expect(
        paint,
        paints..circle(x: marker.dx, y: marker.dy, color: colors.surface),
      );
      final topLeft = tester.getTopLeft(paint);
      final gesture = await tester.startGesture(topLeft + track.point(0.25));
      await tester.pump(sliderTouchHoldDuration);
      await gesture.moveTo(topLeft + track.point(0.4));
      expect(crossingHaptics, 0);
      await gesture.moveTo(topLeft + track.point(0.5));
      await gesture.moveTo(topLeft + track.point(0.6));
      await gesture.moveTo(topLeft + track.point(0.7));
      expect(crossingHaptics, 1);
      await gesture.moveTo(topLeft + track.point(0.3));
      expect(crossingHaptics, 2);
      await gesture.up();
      await tester.pumpAndSettle();
    });
  }

  for (final (reference, markerX, drag, expectedHaptics) in [
    (5.0, 5.0, -110.0, 0),
    (10.0, 5.0, -110.0, 1),
    (30.0, 195.0, 110.0, 1),
    (35.0, 195.0, 110.0, 0),
  ]) {
    testWidgets('reference $reference marks the nearest endpoint', (
      tester,
    ) async {
      final slider = HorizontalSlider(
        value: 20,
        min: 10,
        max: 30,
        referenceValue: reference,
        width: 200,
        thickness: 24,
        onChanged: (_) {},
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(colorScheme: colors),
          home: Center(child: slider),
        ),
      );
      final paint = find.descendant(
        of: find.byWidget(slider),
        matching: find.byType(CustomPaint),
      );
      expect(paint, paints..circle(x: markerX, y: 12, color: colors.surface));
      final gesture = await tester.startGesture(tester.getCenter(paint));
      await tester.pump(sliderTouchHoldDuration);
      await gesture.moveBy(Offset(drag, 0));
      expect(crossingHaptics, expectedHaptics);
      await gesture.up();
      await tester.pumpAndSettle();
    });
  }
}
