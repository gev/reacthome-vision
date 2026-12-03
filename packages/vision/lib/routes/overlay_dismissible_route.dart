import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:glue/env.dart';
import 'package:glue/ir.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vision/glue/widgets/glue_widget.dart';

Route<Ir> makeOverlayDismissibleRouteBuilder({
  required Key key,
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
        LayoutBuilder(
          builder: (context, constraints) => Dismissible(
            key: key,
            direction: DismissDirection.vertical,
            dragStartBehavior: DragStartBehavior.down,
            behavior: HitTestBehavior.deferToChild,
            resizeDuration: null,
            movementDuration: duration,
            dismissThresholds: {
              DismissDirection.up: threshold / constraints.maxHeight,
              DismissDirection.down: threshold / constraints.maxHeight,
            },
            onDismissed: (_) => close(),
            child: Center(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {},
                child: FadeTransition(
                  opacity: animation,
                  child: AnimatedBuilder(
                    animation: animation,
                    builder: (context, _) {
                      return Card(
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
          ),
        ),
      ],
    );
  },
  transitionDuration: duration,
  reverseTransitionDuration: duration,
);
