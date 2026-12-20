import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../value_control.dart';

/// Shared implementation for the horizontal and vertical public sliders.
class LinearSlider extends StatelessWidget {
  final Axis axis;
  final double value, min, max;
  final ValueChanged<double>? onChanged;
  final double? rangeStart;
  final ValueChanged<SliderRange>? onRangeChanged;
  final bool jumpToTap, enableHapticOnTap, enableHapticOnBounds;
  final Color? activeColor, inactiveColor;
  final bool showMinimumMarker;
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
    this.rangeStart,
    this.onRangeChanged,
    required this.min,
    required this.max,
    required this.jumpToTap,
    required this.enableHapticOnTap,
    required this.enableHapticOnBounds,
    required this.activeColor,
    required this.inactiveColor,
    this.showMinimumMarker = false,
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
        rangeStart: rangeStart,
        onRangeChanged: onRangeChanged,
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
        builder: (context, values, thickness) => CustomPaint(
          size: _horizontal
              ? Size(resolvedWidth, thickness)
              : Size(thickness, resolvedHeight),
          painter: _SliderPainter(
            values.end,
            activeColor ?? theme.colorScheme.primary,
            inactiveColor ?? theme.colorScheme.surfaceContainerHighest,
            borderRadius,
            _horizontal,
            showMinimumMarker,
            rangeStart: rangeStart == null ? null : values.start,
          ),
        ),
      );
    },
  );
}

class _SliderPainter extends CustomPainter {
  final double val;
  final double? rangeStart;
  final Color active, inactive;
  final double radius;
  final bool horizontal, showMinimumMarker;
  _SliderPainter(
    this.val,
    this.active,
    this.inactive,
    this.radius,
    this.horizontal,
    this.showMinimumMarker, {
    this.rangeStart,
  });
  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    canvas.drawRRect(rrect, Paint()..color = inactive);
    final start = rangeStart?.clamp(0.0, 1.0) ?? 0.0;
    final end = rangeStart == null ? val : val.clamp(start, 1.0);
    final rect = horizontal
        ? Rect.fromLTWH(
            size.width * start,
            0,
            size.width * (end - start),
            size.height,
          )
        : Rect.fromLTWH(
            0,
            size.height - (size.height * val),
            size.width,
            size.height * val,
          );
    canvas.save();
    canvas.clipRRect(rrect);
    final activePaint = Paint()..color = active;
    final collapsed = rangeStart != null && start == end;
    if ((collapsed || (showMinimumMarker && val <= 0)) && !size.isEmpty) {
      final thickness = horizontal ? size.height : size.width;
      final length = horizontal ? size.width : size.height;
      final markerRadius = math.min(4.0, math.min(thickness, length) / 4);
      final inset = math.min(length / 2, math.max(radius, markerRadius + 2));
      final center = horizontal
          ? Offset(
              (start * length).clamp(inset, length - inset),
              size.height / 2,
            )
          : Offset(size.width / 2, size.height - inset);
      canvas.drawCircle(center, markerRadius, activePaint);
    } else {
      canvas.drawRect(rect, activePaint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SliderPainter old) => true;
}
