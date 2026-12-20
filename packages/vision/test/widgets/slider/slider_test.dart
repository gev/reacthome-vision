import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vision/widgets/slider/circular_slider.dart';
import 'package:vision/widgets/slider/horizontal_slider.dart';
import 'package:vision/widgets/slider/vertical_slider.dart';
import 'package:vision/widgets/value_control.dart';

void main() {
  const accent = Color(0xffcc3322);
  const track = Color(0xff445566);
  const outline = Color(0xffbbccdd);
  final minimumMarkers = <String, (Widget, Offset, Offset)>{
    'horizontal': (
      const HorizontalSlider(
        value: 10,
        min: 10,
        max: 30,
        width: 200,
        thickness: 24,
        borderRadius: 8,
        activeColor: accent,
        inactiveColor: track,
        showMinimumMarker: true,
      ),
      const Offset(8, 12),
      const Offset(100, 12),
    ),
    'vertical': (
      const VerticalSlider(
        value: 10,
        min: 10,
        max: 30,
        height: 200,
        thickness: 24,
        borderRadius: 8,
        activeColor: accent,
        inactiveColor: track,
        showMinimumMarker: true,
      ),
      const Offset(12, 192),
      const Offset(12, 100),
    ),
    'circular': (
      const CircularSlider(
        value: 10,
        min: 10,
        max: 30,
        diameter: 200,
        activeColor: accent,
        inactiveColor: track,
        outlineColor: outline,
        showMinimumMarker: true,
      ),
      const Offset(38, 162),
      const Offset(100, 12),
    ),
  };

  for (final entry in minimumMarkers.entries) {
    testWidgets('${entry.key} retains its track and marks the minimum', (
      tester,
    ) async {
      final (slider, markerPosition, trackPosition) = entry.value;
      await tester.pumpWidget(MaterialApp(home: Center(child: slider)));
      final found = find.byType(CustomPaint).last;
      final size = tester.getSize(found);
      final recorder = ui.PictureRecorder();
      tester.widget<CustomPaint>(found).painter!.paint(Canvas(recorder), size);
      final picture = recorder.endRecording();
      addTearDown(picture.dispose);
      final image = picture.toImageSync(size.width.ceil(), size.height.ceil());
      addTearDown(image.dispose);
      final bytes = await tester.runAsync(
        () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
      );
      int pixelAt(Offset position) => bytes!.getUint32(
        (position.dy.toInt() * image.width + position.dx.toInt()) * 4,
      );

      expect(pixelAt(markerPosition), 0xcc3322ff);
      expect(pixelAt(trackPosition), 0x445566ff);
      if (entry.key == 'circular') {
        for (final y in [0.0, 23.0]) {
          final pixel = pixelAt(Offset(100, y));
          // The inner edge is antialiased against the track.
          expect((pixel >> 24) & 0xff, closeTo(0xbb, 8));
          expect((pixel >> 16) & 0xff, closeTo(0xcc, 8));
          expect((pixel >> 8) & 0xff, closeTo(0xdd, 8));
          expect(pixel & 0xff, 0xff);
        }
      }
    });
  }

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
      await tester.pump(sliderTouchHoldDuration);
      expect(value, closeTo(20, 0.001));
      // Removing an actively animating track must dispose its ticker.
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('${entry.key} lets the scroll view win before the hold', (
      tester,
    ) async {
      final values = <double>[];
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 300,
              height: 300,
              child: ListView(
                controller: scroll,
                children: [
                  Center(child: entry.value(10, values.add)),
                  const SizedBox(height: 600),
                ],
              ),
            ),
          ),
        ),
      );
      final track = tester.getRect(find.byType(CustomPaint).last);
      final point = entry.key == 'circular'
          ? Offset(track.center.dx, track.top + 18)
          : track.center;

      await tester.tapAt(point);
      expect(values, isEmpty);
      final swipe = await tester.startGesture(point);
      await swipe.moveBy(const Offset(0, -25));
      await swipe.moveBy(const Offset(0, -50));
      await tester.pump(sliderTouchHoldDuration);
      expect(scroll.offset, greaterThan(0));
      expect(values, isEmpty);
      await swipe.up();
      await tester.pumpAndSettle();
      scroll.jumpTo(0);
      await tester.pumpAndSettle();

      final mouse = await tester.startGesture(
        point,
        kind: PointerDeviceKind.mouse,
      );
      expect(values, isNotEmpty);
      await mouse.up();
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
      final track = tester.getRect(find.byType(CustomPaint).last);
      final point = entry.key == 'circular'
          ? Offset(track.center.dx, track.top + 18)
          : track.center;
      await tester.tapAt(point);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a custom hold duration controls touch activation', (
    tester,
  ) async {
    final values = <double>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: HorizontalSlider(
            value: 0,
            width: 200,
            touchHoldDuration: const Duration(milliseconds: 250),
            onChanged: values.add,
          ),
        ),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(HorizontalSlider)),
    );
    await tester.pump(const Duration(milliseconds: 249));
    expect(values, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    expect(values.last, closeTo(0.5, 0.001));
    await gesture.up();
    await tester.pumpAndSettle();
  });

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
      await tester.pump(sliderTouchHoldDuration);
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
