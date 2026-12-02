import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../value_control.dart';

class CircularSlider extends StatelessWidget {
  final double value;
  final ValueChanged<double>? onChanged;
  final double min;
  final double max;

  /// Fits the smaller bounded parent dimension when omitted.
  /// Defaults to 150 when both dimensions are unbounded.
  final double? diameter;
  final double width;
  final double? focusedWidth;
  final double startAngle;
  final double endAngle;
  final Color? activeColor;
  final Color? inactiveColor;
  final StrokeCap cap;
  final Duration animationDuration;
  final Curve animationCurve;
  final bool jumpToTap;
  final bool enableHapticOnTap;
  final bool enableHapticOnBounds;

  const CircularSlider({
    super.key,
    required this.value,
    this.diameter,
    this.onChanged,
    this.min = 0.0,
    this.max = 1.0,
    this.width = 24.0,
    this.focusedWidth,
    this.startAngle = -math.pi * 1.25,
    this.endAngle = math.pi * 0.25,
    this.activeColor,
    this.inactiveColor,
    this.cap = StrokeCap.round,
    this.animationDuration = const Duration(milliseconds: 300),
    this.animationCurve = Curves.easeOutBack,
    this.jumpToTap = true,
    this.enableHapticOnTap = true,
    this.enableHapticOnBounds = true,
  }) : assert(startAngle < endAngle, 'startAngle must be less than endAngle');

  double _valueAt(Offset position, double diameter) {
    final center = Offset(diameter / 2, diameter / 2);
    final offset = position - center;
    final angle =
        (math.atan2(offset.dy, offset.dx) - startAngle) % (2 * math.pi);
    final sweep = endAngle - startAngle;
    if (angle > sweep) {
      return (angle - sweep) < (2 * math.pi - angle) ? 1.0 : 0.0;
    }
    return (angle / sweep).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final available = math.min(constraints.maxWidth, constraints.maxHeight);
      final resolvedDiameter = math.min(
        diameter ?? (available.isFinite ? available : 150.0),
        available,
      );
      final theme = Theme.of(context);
      return Align(
        widthFactor: 1,
        heightFactor: 1,
        child: SizedBox.square(
          dimension: resolvedDiameter,
          child: ValueControl(
            value: value,
            onChanged: onChanged,
            min: min,
            max: max,
            jumpToTap: jumpToTap,
            enableHapticOnTap: enableHapticOnTap,
            enableHapticOnBounds: enableHapticOnBounds,
            interactionExtent: width,
            focusedExtent: focusedWidth ?? width,
            animationDuration: animationDuration,
            animationCurve: animationCurve,
            changeThreshold: 0.001,
            valueAt: (position) => _valueAt(position, resolvedDiameter),
            builder: (context, value, thickness) => CustomPaint(
              size: Size.square(resolvedDiameter),
              painter: _SliderPainter(
                normalizedValue: value,
                startAngle: startAngle,
                endAngle: endAngle,
                strokeWidth: thickness,
                activeColor: activeColor ?? theme.colorScheme.primary,
                inactiveColor:
                    inactiveColor ?? theme.colorScheme.surfaceContainerHighest,
                cap: cap,
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _SliderPainter extends CustomPainter {
  final double normalizedValue;
  final double startAngle;
  final double endAngle;
  final double strokeWidth;
  final Color activeColor;
  final Color inactiveColor;
  final StrokeCap cap;

  _SliderPainter({
    required this.normalizedValue,
    required this.startAngle,
    required this.endAngle,
    required this.strokeWidth,
    required this.activeColor,
    required this.inactiveColor,
    required this.cap,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    final maxPossibleWidth = math.max(strokeWidth, 36.0);
    final radius = math.max(0.0, (size.width / 2) - (maxPossibleWidth / 2));
    if (radius == 0) return;

    final rect = Rect.fromCircle(center: center, radius: radius);
    final sweep = endAngle - startAngle;

    final pBg = Paint()
      ..color = inactiveColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = cap;
    final pAc = Paint()
      ..color = activeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = cap;

    canvas.drawArc(rect, startAngle, sweep, false, pBg);

    double activeSweep = sweep * normalizedValue.clamp(0.0, 1.0);

    if (activeSweep.abs() > 0.0001) {
      canvas.drawArc(rect, startAngle, activeSweep, false, pAc);
    }
  }

  @override
  bool shouldRepaint(_SliderPainter old) => true;
}
