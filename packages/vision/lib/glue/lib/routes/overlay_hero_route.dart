import 'package:glue/either.dart';
import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vision/routes/overlay_hero_route.dart';

final Ir overlayHeroRoute = IrSpecial(overlayHeroRouteImpl);

Eval<Ir> overlayHeroRouteImpl(List<Ir> ir) => getRuntime().bind((runtime) {
  switch (ir) {
    case [IrObject(:final properties)]:
      final screen = properties['screen'];
      if (screen == null) {
        return throwError(wrongArgumentType(['`screen` propery required']));
      }

      final props = runEval(
        eval(IrObject(properties.remove('screen').unlock)),
        runtime,
      );

      return props.match((err) => Eval((_) => Left(err)), (success) {
        switch (success) {
          case (IrObject(:final properties), _):
            final tag = properties['tag'];
            if (tag == null) {
              return throwError(wrongArgumentType(['Hero `tag` required']));
            }
            return Eval.pure(
              IrNativeValue(
                Value(
                  (settings) => makeOverlayHeroRouteBuilder(
                    key: GlobalKey(),
                    tag: tag,
                    screen: screen,
                    opacity: toDouble(properties['opacity']) ?? 1,
                    elevation: toDouble(properties['elevation']) ?? 24,
                    threshold: toDouble(properties['threshold']) ?? 50,
                    duration:
                        to<Duration>(properties['duration']) ??
                        const Duration(milliseconds: 300),
                    env: runtime.env,
                    settings: settings,
                  ),
                ),
              ),
            );
          default:
            return throwError(
              wrongArgumentType(['Properties` object required']),
            );
        }
      });

    default:
      return throwError(wrongArgumentType(['Route `Object` required']));
  }
});
