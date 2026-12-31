import 'dart:ui';

import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:vision/glue/lib/canvas/handler.dart';

final Ir drawRect = _draw<Rect>(
  (rect, paint) =>
      (canvas) => canvas.drawRect(rect, paint),
);
final Ir drawRRect = _draw<RRect>(
  (rect, paint) =>
      (canvas) => canvas.drawRRect(rect, paint),
);

Ir _draw<T>(CanvasHandler Function(T, Paint) draw) => IrNativeFunc((arg) {
  final rect = to<T>(arg);
  if (rect == null) return throwError(wrongArgumentType(['$T']));
  return Eval.pure(
    IrNativeFunc((arg) {
      final paint = to<Paint>(arg);
      if (paint == null) return throwError(wrongArgumentType(['Paint']));
      return Eval.pure(toIr(draw(rect, paint)));
    }),
  );
});
