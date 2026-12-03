import 'package:glue/env.dart';
import 'package:glue/ir.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vision/glue/widgets/glue_widget.dart';

Route<Ir> makeOverlayRouteBuilder({
  required Key key,
  required Object tag,
  required Ir screen,
  required double opacity,
  required double elevation,
  required Duration duration,
  required Env env,
  required RouteSettings settings,
}) => PageRouteBuilder(
  settings: settings,
  opaque: false,
  pageBuilder: (context, animation, secondaryAnimation) {
    var isClosing = false;
    final navigator = Navigator.of(context);
    final theme = Theme.of(context);
    final scrimColor = theme.colorScheme.scrim;
    final content = Material(
      type: MaterialType.transparency,
      child: GlueWidget(expression: screen, env: env),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        isClosing = true;
        navigator.pop();
      },
      onVerticalDragUpdate: (details) {
        if (!isClosing && details.delta.dy.abs() > 10) {
          isClosing = true;
          navigator.pop();
        }
      },
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, _) {
          return Container(
            color: scrimColor.withValues(alpha: opacity * animation.value),
            child: Center(
              child: Hero(
                tag: tag,
                flightShuttleBuilder:
                    (_, _, direction, fromContext, toContext) =>
                        direction == HeroFlightDirection.push
                        ? FittedBox(fit: BoxFit.fill, child: toContext.widget)
                        : toContext.widget,
                child: AnimatedBuilder(
                  animation: animation,
                  builder: (context, _) {
                    return Card(
                      key: key,
                      elevation: elevation * animation.value,
                      clipBehavior: Clip.antiAlias,
                      color: Colors.transparent,
                      margin: EdgeInsets.zero,
                      child: content,
                    );
                  },
                ),
              ),
            ),
          );
        },
      ),
    );
  },
  transitionDuration: duration,
  reverseTransitionDuration: duration,
);
