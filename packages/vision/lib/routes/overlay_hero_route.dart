import 'package:flutter/gestures.dart' show DragStartBehavior;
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
          child: _DraggableHeroForeground(
            threshold: threshold,
            duration: duration,
            onDismiss: close,
            child: Hero(
              tag: tag,
              flightShuttleBuilder: (_, _, _, _, toContext) {
                // Keep the destination layout fixed while the flight clip moves.
                final size = (toContext.findRenderObject() as RenderBox).size;
                return ClipRect(
                  child: OverflowBox(
                    minWidth: size.width,
                    maxWidth: size.width,
                    minHeight: size.height,
                    maxHeight: size.height,
                    child: toContext.widget,
                  ),
                );
              },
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

class _DraggableHeroForeground extends StatefulWidget {
  const _DraggableHeroForeground({
    required this.threshold,
    required this.duration,
    required this.onDismiss,
    required this.child,
  });

  final double threshold;
  final Duration duration;
  final VoidCallback onDismiss;
  final Widget child;

  @override
  State<_DraggableHeroForeground> createState() =>
      _DraggableHeroForegroundState();
}

class _DraggableHeroForegroundState extends State<_DraggableHeroForeground>
    with SingleTickerProviderStateMixin {
  late final _offset = AnimationController.unbounded(vsync: this);
  double? _dragStartY;
  double _dragStartOffset = 0;
  bool _isClosing = false;

  void _returnToCenter() {
    _dragStartY = null;
    if (_isClosing) return;
    _offset.animateTo(0, duration: widget.duration, curve: Curves.easeOut);
  }

  @override
  void dispose() {
    _offset.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _offset,
    builder: (context, child) =>
        Transform.translate(offset: Offset(0, _offset.value), child: child),
    child: Listener(
      onPointerCancel: (_) => _returnToCenter(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onTap: () {},
        onVerticalDragDown: (details) {
          if (_isClosing) return;
          _offset.stop();
          _dragStartY = details.globalPosition.dy;
          _dragStartOffset = _offset.value;
        },
        onVerticalDragUpdate: (details) {
          final startY = _dragStartY;
          if (_isClosing || startY == null) return;
          final distance = details.globalPosition.dy - startY;
          _offset.value = _dragStartOffset + distance;
        },
        onVerticalDragEnd: (_) {
          if (_isClosing || _dragStartY == null) return;
          final distance = _offset.value - _dragStartOffset;
          _dragStartY = null;
          if (distance.abs() >= widget.threshold) {
            setState(() => _isClosing = true);
            // Lay out the translated Hero before its return flight is captured.
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) widget.onDismiss();
            });
          } else {
            _returnToCenter();
          }
        },
        onVerticalDragCancel: _returnToCenter,
        child: widget.child,
      ),
    ),
  );
}
