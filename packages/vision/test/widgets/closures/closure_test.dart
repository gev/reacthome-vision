import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vision/widgets/closures/closure_control.dart';
import 'package:vision/widgets/closures/double_curtain.dart';
import 'package:vision/widgets/closures/double_gate.dart';
import 'package:vision/widgets/closures/left_curtain.dart';
import 'package:vision/widgets/closures/left_gate.dart';
import 'package:vision/widgets/closures/right_curtain.dart';
import 'package:vision/widgets/closures/right_gate.dart';
import 'package:vision/widgets/closures/shutter.dart';

typedef ClosureFactory = ClosureControl Function({
  required double value,
  ValueChanged<double>? onChanged,
  bool jumpToTap,
  bool translucent,
});

void main() {
  final factories = <String, ClosureFactory>{
    'left curtain': LeftCurtain.new,
    'right curtain': RightCurtain.new,
    'double curtain': DoubleCurtain.new,
    'left gate': LeftGate.new,
    'right gate': RightGate.new,
    'double gate': DoubleGate.new,
    'shutter': Shutter.new,
  };
  for (final entry in factories.entries) {
    testWidgets('${entry.key} maps taps and disposes during animation', (
      tester,
    ) async {
      var value = 0.0;
      late ClosureControl control;
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: StatefulBuilder(
              builder: (context, setState) {
                control = entry.value(
                  value: value,
                  onChanged: (next) => setState(() => value = next),
                );
                return control;
              },
            ),
          ),
        ),
      );
      final rect = tester.getRect(find.byType(CustomPaint).last);
      final local = control.direction == ClosureDirection.both
          ? Offset(
              (control.width - control.frameRadius) / 4,
              control.height / 2,
            )
          : Offset(control.width / 2, control.height / 2);
      final gesture = await tester.startGesture(rect.topLeft + local);
      await tester.pump(const Duration(milliseconds: 50));
      expect(value, closeTo(0.5, 0.0001));
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('${entry.key} ignores transparent empty space', (tester) async {
      var changes = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: entry.value(
              value: 0,
              translucent: true,
              onChanged: (_) => changes++,
            ),
          ),
        ),
      );
      final rect = tester.getRect(find.byType(CustomPaint).last);
      await tester.tapAt(rect.center);
      await tester.pumpAndSettle();
      expect(changes, 0);
    });

    testWidgets('${entry.key} preserves relative drag direction', (
      tester,
    ) async {
      var value = 0.2;
      late ClosureControl control;
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: StatefulBuilder(
              builder: (context, setState) {
                control = entry.value(
                  value: value,
                  jumpToTap: false,
                  onChanged: (next) => setState(() => value = next),
                );
                return control;
              },
            ),
          ),
        ),
      );
      final rect = tester.getRect(find.byType(CustomPaint).last);
      final start = control.direction == ClosureDirection.both
          ? Offset(rect.center.dx + 10, rect.center.dy)
          : rect.center;
      final delta = switch (control.direction) {
        ClosureDirection.left => Offset(control.width * 0.2, 0),
        ClosureDirection.right => Offset(-control.width * 0.2, 0),
        // Cross the center while retaining the right panel's direction.
        ClosureDirection.both => Offset(
          -(control.width - control.frameRadius) * 0.1,
          0,
        ),
        ClosureDirection.down => Offset(0, control.height * 0.2),
      };
      final gesture = await tester.startGesture(start);
      await tester.pump();
      expect(value, 0.2);
      await gesture.moveBy(delta);
      await tester.pump();
      expect(value, closeTo(0.4, 0.0001));
      await gesture.up();
      await tester.pumpAndSettle();
    });
  }
}
