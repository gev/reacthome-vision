import 'package:flutter/widgets.dart';
import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:vision/glue/widgets/glue_await.dart';

/// Build once when all supplied states satisfy Glue's exists? predicate.
final awaitValue = IrNativeFunc((Ir lambda) {
  return Eval.pure(
    IrSpecial((rawArgs) {
      return sequenceAll(rawArgs.map(eval).toList()).bind((args) {
        final (inputs, isList) = switch (args) {
          [IrList(:final elements)] => (elements.unlock, true),
          _ => (args, false),
        };
        final states = inputs
            .expand(
              (input) => switch (input) {
                IrList(:final elements) => elements.unlock,
                _ => [input],
              },
            )
            .map(to<ValueNotifier>)
            .toList();
        if (states.isEmpty || states.contains(null)) {
          return throwError(
            wrongArgumentType(['function', 'one or more ValueNotifiers']),
          );
        }
        return Eval.pure(
          toIr(
            GlueAwait(
              lambda: lambda,
              notifiers: states.cast<ValueNotifier>(),
              isList: isList,
            ),
          ),
        );
      });
    }),
  );
});
