import 'package:material_ui/material_ui.dart';

import '../value_control.dart';

/// Shared implementation for the horizontal and vertical public sliders.
class LinearSlider extends StatelessWidget {
  final Axis axis;
  final double value, min, max;
  final ValueChanged<double>? onChanged;
  final bool jumpToTap, enableHapticOnTap, enableHapticOnBounds;
  final Color? activeColor, inactiveColor;
  final double? width, height;
  final double? focusedThickness;
  final double borderRadius;
  final Duration animationDuration, touchHoldDuration;
  final Curve animationCurve;

  const LinearSlider({
    super.key,
    required this.axis,
    required this.value,
    required this.onChanged,
    required this.min,
    required this.max,
    required this.jumpToTap,
    required this.enableHapticOnTap,
    required this.enableHapticOnBounds,
    required this.activeColor,
    required this.inactiveColor,
    required this.width,
    required this.height,
    required this.focusedThickness,
    required this.borderRadius,
    required this.animationDuration,
    this.touchHoldDuration = sliderTouchHoldDuration,
    required this.animationCurve,
  });

  bool get _horizontal => axis == Axis.horizontal;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final theme = Theme.of(context);
      // Fill bounded dimensions; retain useful defaults in unbounded layouts.
      final resolvedWidth = constraints.constrainWidth(
        width ??
            (constraints.hasBoundedWidth
                ? constraints.maxWidth
                : (_horizontal ? 250 : 40)),
      );
      final resolvedHeight = constraints.constrainHeight(
        height ??
            (constraints.hasBoundedHeight
                ? constraints.maxHeight
                : (_horizontal ? 40 : 250)),
      );
      final thickness = _horizontal ? resolvedHeight : resolvedWidth;
      return ValueControl(
        axis: axis,
        value: value,
        onChanged: onChanged,
        min: min,
        max: max,
        jumpToTap: jumpToTap,
        enableHapticOnTap: enableHapticOnTap,
        enableHapticOnBounds: enableHapticOnBounds,
        touchHoldDuration: touchHoldDuration,
        interactionExtent: thickness,
        focusedExtent: focusedThickness ?? thickness,
        animationDuration: animationDuration,
        animationCurve: animationCurve,
        valueAt: (position) => _horizontal
            ? (resolvedWidth == 0 ? 0 : position.dx / resolvedWidth)
            : (resolvedHeight == 0 ? 0 : 1.0 - position.dy / resolvedHeight),
        relativeDrag: true,
        builder: (context, value, thickness) => CustomPaint(
          size: _horizontal
              ? Size(resolvedWidth, thickness)
              : Size(thickness, resolvedHeight),
          painter: _SliderPainter(
            value,
            activeColor ?? theme.colorScheme.primary,
            inactiveColor ?? theme.colorScheme.surfaceContainerHighest,
            borderRadius,
            _horizontal,
          ),
        ),
      );
    },
  );
}

class _SliderPainter extends CustomPainter {
  final double val;
  final Color active, inactive;
  final double radius;
  final bool horizontal;
  _SliderPainter(
    this.val,
    this.active,
    this.inactive,
    this.radius,
    this.horizontal,
  );
  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    canvas.drawRRect(rrect, Paint()..color = inactive);
    final rect = horizontal
        ? Rect.fromLTWH(0, 0, size.width * val, size.height)
        : Rect.fromLTWH(
            0,
            size.height - (size.height * val),
            size.width,
            size.height * val,
          );
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawRect(rect, Paint()..color = active);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SliderPainter old) => true;
}
