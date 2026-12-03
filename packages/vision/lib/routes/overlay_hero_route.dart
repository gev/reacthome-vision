import 'package:glue/env.dart';
import 'package:glue/ir.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vision/glue/widgets/glue_widget.dart';

Route<Ir> makeOverlayHeroRouteBuilder({
  required Key key,
  required Object tag,
  required Ir screen,
  required double opacity,
  required double elevation,
  required Duration duration,
  required Env env,
  required RouteSettings settings,
  double threshold = 50,
}) => PageRouteBuilder(
  settings: settings,
  opaque: false,
  pageBuilder: (context, animation, secondaryAnimation) {
    var isClosing = false;
    double? dragStartY;
    final navigator = Navigator.of(context);
    final theme = Theme.of(context);
    final scrimColor = theme.colorScheme.scrim;
    final content = Material(
      type: MaterialType.transparency,
      child: GlueWidget(expression: screen, env: env),
    );
    void close() {
      if (isClosing) return;
      isClosing = true;
      navigator.pop();
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: close,
          child: AnimatedBuilder(
            animation: animation,
            builder: (context, _) => ColoredBox(
              color: scrimColor.withValues(alpha: opacity * animation.value),
            ),
          ),
        ),
        Center(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            // Claim taps on the foreground without dismissing the route.
            onTap: () {},
            onVerticalDragDown: (details) {
              dragStartY = details.globalPosition.dy;
            },
            onVerticalDragUpdate: (details) {
              final startY = dragStartY;
              if (startY != null &&
                  (details.globalPosition.dy - startY).abs() >= threshold) {
                close();
              }
            },
            onVerticalDragEnd: (_) => dragStartY = null,
            onVerticalDragCancel: () => dragStartY = null,
            child: Hero(
              tag: tag,
              flightShuttleBuilder: (_, _, direction, fromContext, toContext) =>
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
        ),
      ],
    );
  },
  transitionDuration: duration,
  reverseTransitionDuration: duration,
);
