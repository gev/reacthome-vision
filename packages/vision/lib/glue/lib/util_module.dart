import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue/module.dart';
import 'package:vision/glue/lib/util/hash.dart';

final ModuleInfo utilModule = nativeModule('ffi.vision.util', [
  ('hash', hashString),
  (
    'number-to-string',
    IrNativeFunc(
      (value) => switch (value) {
        IrInteger(:final value) => Eval.pure(IrString(value.toString())),
        IrFloat(:final value) => Eval.pure(IrString(value.toString())),
        _ => throwError(wrongArgumentType(['number'])),
      },
    ),
  ),
]);
