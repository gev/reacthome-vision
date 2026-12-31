import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:glue/compile.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue/parse.dart';
import 'package:glue/runtime.dart';
import 'package:vision/glue/env.dart';
import 'package:vision/glue/lib/canvas/handler.dart';

CanvasHandler _draw(String expression) {
  final ir = parseGlue(expression)
      .match((e) => throw FormatException(e.message), compile);
  return runEval(eval(ir), Runtime.initial(visionEnv)).match(
    (error) => throw FormatException(error.toString()),
    (result) => to<CanvasHandler>(result.$1)!,
  );
}

void main() {
  test('draw-rect forwards a Rect and Paint to Canvas.drawRect', () {
    final draw = _draw('''
      (draw-rect (rect-from-ltwh 1 5 4 6) (paint-style :color "#336699"))
    ''');
    expect(
      draw,
      paints..rect(
        rect: const Rect.fromLTWH(1, 5, 4, 6),
        color: const Color(0xff336699),
      ),
    );
  });

  test('draw-rrect forwards an RRect and Paint to Canvas.drawRRect', () {
    final draw = _draw('''
      (draw-rrect
        (rrect-from-rect-and-radius (rect-from-ltwh 21 5 8 6) (radius-circular 2))
        (paint-style :color "#336699"))
    ''');
    expect(
      draw,
      paints..rrect(
        rrect: RRect.fromRectAndRadius(
          const Rect.fromLTWH(21, 5, 8, 6),
          const Radius.circular(2),
        ),
        color: const Color(0xff336699),
      ),
    );
  });

  test('draw-rect rejects a list in place of a Rect', () {
    expect(
      () => _draw('(draw-rect (list 1 2 3 4) (paint-style :stroke-width 1))'),
      throwsFormatException,
    );
  });
}
