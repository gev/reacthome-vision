import 'package:material_ui/material_ui.dart';

import '../value_control.dart';

enum ClosureDirection { left, right, both, down }

/// Common configuration and interaction for curtains, gates, and shutters.
abstract class ClosureControl extends StatelessWidget {
  final double value;
  final ValueChanged<double>? onChanged;
  final bool translucent, jumpToTap, enableHapticOnTap, enableHapticOnBounds;
  final Color? activeColor, inactiveColor;
  final double width, height, frameRadius, edgeRadius, focusedRadius;
  final Duration animationDuration;
  final Curve animationCurve;

  const ClosureControl({
    super.key,
    required this.value,
    required this.width,
    required this.height,
    this.onChanged,
    this.translucent = false,
    this.jumpToTap = true,
    this.enableHapticOnTap = true,
    this.enableHapticOnBounds = true,
    this.activeColor,
    this.inactiveColor,
    this.frameRadius = 4.0,
    this.edgeRadius = 16.0,
    this.focusedRadius = 32.0,
    this.animationDuration = const Duration(milliseconds: 300),
    this.animationCurve = Curves.easeOutBack,
  });

  ClosureDirection get direction;

  CustomPainter createPainter(
    double value,
    double radius,
    Color active,
    Color inactive,
  );

  double _valueAt(Offset position) => switch (direction) {
    ClosureDirection.left => position.dx / width,
    ClosureDirection.right => 1.0 - position.dx / width,
    ClosureDirection.down => position.dy / height,
    ClosureDirection.both =>
      (position.dx < width / 2 ? position.dx : width - position.dx) /
          ((width - frameRadius) / 2),
  };

  double _dragDelta(Offset start, Offset current) {
    if (direction == ClosureDirection.both) {
      // Keep the initial panel's direction even when crossing the center.
      final delta = current.dx - start.dx;
      return (start.dx < width / 2 ? delta : -delta) /
          ((width - frameRadius) / 2);
    }
    return _valueAt(current) - _valueAt(start);
  }

  Widget _buildTrack(BuildContext context, double value, double radius) {
    final colors = Theme.of(context).colorScheme;
    return CustomPaint(
      size: Size(width, height),
      painter: createPainter(
        value,
        radius,
        activeColor ?? colors.primary,
        inactiveColor ?? colors.surfaceContainerHighest,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ValueControl(
    value: value,
    min: 0,
    max: 1,
    onChanged: onChanged,
    axis: direction == ClosureDirection.down ? Axis.vertical : Axis.horizontal,
    jumpToTap: jumpToTap,
    enableHapticOnTap: enableHapticOnTap,
    enableHapticOnBounds: enableHapticOnBounds,
    interactionExtent: edgeRadius,
    focusedExtent: focusedRadius,
    animationDuration: animationDuration,
    animationCurve: animationCurve,
    relativeDrag: true,
    behavior: translucent
        ? HitTestBehavior.deferToChild
        : HitTestBehavior.opaque,
    valueAt: _valueAt,
    dragDelta: _dragDelta,
    builder: (context, values, radius) =>
        _buildTrack(context, values.end, radius),
  );
}
