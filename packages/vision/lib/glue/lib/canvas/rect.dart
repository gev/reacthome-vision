import 'dart:ui';

import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';

final Ir rectFromLTWH = IrSpecial((args) {
  return sequenceAll(args.map(eval).toList()).bind((values) {
    if (values.map(toDouble).toList() case [
      final double left,
      final double top,
      final double width,
      final double height,
    ]) {
      return Eval.pure(toIr(Rect.fromLTWH(left, top, width, height)));
    }
    return throwError(wrongArgumentType(['left, top, width, height']));
  });
});

final Ir rrectFromRectAndRadius = IrNativeFunc((value) {
  final rect = to<Rect>(value);
  if (rect == null) return throwError(wrongArgumentType(['Rect']));
  return Eval.pure(
    IrNativeFunc((value) {
      final radius = to<Radius>(value);
      if (radius == null) return throwError(wrongArgumentType(['Radius']));
      return Eval.pure(toIr(RRect.fromRectAndRadius(rect, radius)));
    }),
  );
});
