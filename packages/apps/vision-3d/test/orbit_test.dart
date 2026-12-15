import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter3d/flutter3d.dart' show Vector3;
import 'package:flutter_test/flutter_test.dart';
import 'package:vision_3d/viewport_3d.dart';

void main() {
  testWidgets('wheel and trackpad zoom without orbit, left drag orbits', (
    tester,
  ) async {
    late Vector3 eye;
    late bool moving;
    await tester.pumpWidget(
      OrbitControls(
        distance: 5,
        builder: (p, active) {
          moving = active;
          eye = p;
          return const SizedBox.expand();
        },
      ),
    );
    expect(moving, isFalse);
    final axis = eye.normalized();
    const center = Offset(100, 100);
    await tester.sendEventToBinding(
      const PointerScrollEvent(position: center, scrollDelta: Offset(0, -40)),
    );
    await tester.pump();
    expect(moving, isTrue);
    expect(eye.length, lessThan(5));
    expect((eye.normalized() - axis).length, lessThan(1e-5));
    final trackpad = await tester.createGesture(
      kind: PointerDeviceKind.trackpad,
    );
    await trackpad.panZoomStart(center);
    await trackpad.panZoomUpdate(center, pan: const Offset(20, -80));
    await trackpad.panZoomEnd();
    await tester.pump();
    expect(eye.length, greaterThan(5));
    expect((eye.normalized() - axis).length, lessThan(1e-5));
    final distance = eye.length;
    final mouse = await tester.startGesture(
      center,
      kind: PointerDeviceKind.mouse,
    );
    await mouse.moveBy(const Offset(50, 0));
    await tester.pump();
    expect(moving, isTrue);
    await mouse.up();
    await tester.pump(const Duration(milliseconds: 350));
    expect(moving, isFalse);
    expect(eye.length, closeTo(distance, 1e-5));
    expect((eye.normalized() - axis).length, greaterThan(0.1));
  });
}
