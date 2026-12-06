import 'package:flutter/widgets.dart';
import 'package:glue/context.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:vision/glue/app.dart';
import 'package:vision/glue/lib/navigation/find_navigator.dart';
import 'package:vision/navigation/multi_navigator_tracker.dart';

Ir removeRoute(bool rootNavigator) => IrNativeFunc((Ir ir) {
  return getRuntime().bind((runtime) {
    final context = getFromContext<BuildContext>(runtime.context);
    return evalRoute(ir).bind((entry) {
      final navigator = findNavigator(
        context,
        rootNavigator,
        entry.targetNavigator,
      );
      if (navigator != null) {
        final routes = MultiNavigatorTracker.findRoutesByNameAndParams(
          navigator,
          entry.route,
          entry.args,
        );
        for (final route in routes) {
          if (route.isActive) {
            navigator.removeRoute(route);
          }
        }
      }
      return Eval.pure(IrVoid());
    });
  });
});
