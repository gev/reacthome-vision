import 'package:flutter/widgets.dart';
import 'package:glue/context.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:vision/glue/extract.dart';
import 'package:vision/glue/runtime/scope.dart';

Widget? evaluateWidget(
  BuildContext context,
  Scope scope,
  Ir lambda,
  List<Ir> args,
) {
  final runtime = scope.reactiveRuntime.runtime;
  final result = runEval(
    apply(lambda, args),
    runtime.copyWith(
      context: putToContext<BuildContext>(runtime.context, context),
    ),
  );
  return result.match<Widget?>(
    (error) {
      scope.log.error(error);
      return null;
    },
    (res) {
      final child = extractLast<Widget>(res.$1);
      if (child == null) scope.log.error('Widget required');
      return child;
    },
  );
}
