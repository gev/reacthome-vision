import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../value_control.dart';
import 'slider_reference.dart';

double _trackRadius(double diameter, double strokeWidth) =>
    math.max(0.0, (diameter - strokeWidth) / 2);

class CircularSlider extends CircularSliderBase {
  final double value;
  final ValueChanged<double>? onChanged;

  const CircularSlider({
    super.key,
    required this.value,
    this.onChanged,
    super.referenceValue,
    super.diameter,
    super.trimEmptySpace,
    super.min,
    super.max,
    super.thickness,
    super.focusedThickness,
    super.width,
    super.focusedWidth,
    super.startAngle,
    super.endAngle,
    super.activeColor,
    super.inactiveColor,
    super.outlineColor,
    super.showMinimumMarker,
    super.cap,
    super.animationDuration,
    super.touchHoldDuration,
    super.animationCurve,
    super.jumpToTap,
    super.enableHapticOnTap,
    super.enableHapticOnBounds,
  });

  @override
  double get trackValue => value;

  @override
  ValueChanged<double>? get onTrackChanged => onChanged;
}

/// Shared track, layout, and gestures for the circular sliders.
abstract class CircularSliderBase extends StatelessWidget {
  @protected
  double get trackValue;

  @protected
  double? get trackRangeStart => null;

  @protected
  ValueChanged<double>? get onTrackChanged => null;

  @protected
  ValueChanged<SliderRange>? get onTrackRangeChanged => null;

  final double min;
  final double max;

  /// Independent track marker in the same units as min and max.
  final double? referenceValue;

  /// Fits the smaller bounded parent dimension when omitted.
  /// Defaults to 150 when both dimensions are unbounded.
  final double? diameter;

  /// Removes unused space around the arc without resizing the dial.
  final bool trimEmptySpace;

  /// Stroke thickness of the circular track.
  final double thickness;
  final double? focusedThickness;

  double get width => thickness;
  double? get focusedWidth => focusedThickness;
  final double startAngle;
  final double endAngle;
  final Color? activeColor;
  final Color? inactiveColor;
  final Color? outlineColor;
  final bool showMinimumMarker;
  final StrokeCap cap;
  final Duration animationDuration;

  /// Touch must stay on the slider for this long. Zero starts immediately.
  final Duration touchHoldDuration;
  final Curve animationCurve;
  final bool jumpToTap;
  final bool enableHapticOnTap;
  final bool enableHapticOnBounds;

  const CircularSliderBase({
    super.key,
    this.diameter,
    this.trimEmptySpace = false,
    this.min = 0.0,
    this.max = 1.0,
    this.referenceValue,
    double? thickness,
    double? focusedThickness,
    double? width,
    double? focusedWidth,
    this.startAngle = -math.pi * 1.25,
    this.endAngle = math.pi * 0.25,
    this.activeColor,
    this.inactiveColor,
    this.outlineColor,
    this.showMinimumMarker = false,
    this.cap = StrokeCap.round,
    this.animationDuration = const Duration(milliseconds: 300),
    this.touchHoldDuration = sliderTouchHoldDuration,
    this.animationCurve = Curves.easeOutBack,
    this.jumpToTap = true,
    this.enableHapticOnTap = true,
    this.enableHapticOnBounds = true,
  }) : assert(startAngle < endAngle, 'startAngle must be less than endAngle'),
       thickness = thickness ?? width ?? 24.0,
       focusedThickness = focusedThickness ?? focusedWidth;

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

  double _dragDelta(Offset previous, Offset current, double diameter) {
    final center = Offset(diameter / 2, diameter / 2);
    final from = previous - center;
    final to = current - center;
    final delta = math.atan2(to.dy, to.dx) - math.atan2(from.dy, from.dx);
    return ((delta + math.pi) % (2 * math.pi) - math.pi) /
        (endAngle - startAngle);
  }

  Rect _arcBounds(double diameter, double stroke, {double bleed = 0}) {
    final square = Offset.zero & Size.square(diameter);
    if (diameter == 0) return square;
    final sweep = endAngle - startAngle;
    final radius = _trackRadius(diameter, stroke);
    final halfStroke = stroke / 2;

    double extent(double direction) {
      final angle = (direction - startAngle) % (2 * math.pi);
      if (angle <= sweep) return diameter;
      // Project each endpoint and its cap onto the requested axis.
      double endpoint(double delta, double sign) {
        final projection = math.cos(delta);
        final capExtent = switch (cap) {
          StrokeCap.round => halfStroke,
          StrokeCap.butt => halfStroke * projection.abs(),
          StrokeCap.square =>
            halfStroke *
                (projection.abs() + math.max(0.0, sign * math.sin(delta))),
        };
        return radius * projection + capExtent;
      }

      return diameter / 2 +
          bleed +
          math.max(
            endpoint(startAngle - direction, 1),
            endpoint(endAngle - direction, -1),
          );
    }

    return square.intersect(
      Rect.fromLTRB(
        diameter - extent(math.pi),
        diameter - extent(-math.pi / 2),
        extent(0),
        extent(math.pi / 2),
      ),
    );
  }

  double _cropAlignment(double leadingTrim, double totalTrim) =>
      totalTrim > 0 ? 2 * leadingTrim / totalTrim - 1 : 0;

  double _diameterFor(BoxConstraints constraints) {
    final available = math.min(constraints.maxWidth, constraints.maxHeight);
    return math.min(
      diameter ?? (available.isFinite ? available : 150.0),
      available,
    );
  }

  Rect _layoutBounds(double size) => trimEmptySpace
      ? _arcBounds(
          size,
          math.max(thickness, focusedThickness ?? thickness),
          bleed: 1,
        )
      : Offset.zero & Size.square(size);

  /// Align a neighboring column to the resting track, accounting for the
  /// extra space reserved for focus and the column's trailing touch area.
  Widget withSide({
    required Widget side,
    Widget? label,
    double spacing = 0,
    double bottomInset = 0,
  }) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: spacing,
    children: [
      Expanded(
        child: Stack(
          alignment: Alignment.center,
          children: [
            this,
            if (label != null) Positioned.fill(child: Center(child: label)),
          ],
        ),
      ),
      Expanded(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = _diameterFor(constraints);
            final track = _arcBounds(size, thickness);
            final bounds = _layoutBounds(size);
            return Padding(
              padding: EdgeInsets.only(
                top: math.max(0, track.top - bounds.top),
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: track.height + bottomInset,
                ),
                child: side,
              ),
            );
          },
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final resolvedDiameter = _diameterFor(constraints);
      final theme = Theme.of(context);
      final minimumTouchWidth = switch (theme.platform) {
        TargetPlatform.android => kMinInteractiveDimension,
        TargetPlatform.iOS => 44.0,
        _ => 0.0,
      };
      final touchWidth = math.max(
        resolvedDiameter / 2 * 0.4,
        minimumTouchWidth,
      );
      final bounds = _layoutBounds(resolvedDiameter);
      final trimmedWidth = resolvedDiameter - bounds.width;
      final trimmedHeight = resolvedDiameter - bounds.height;
      final trim = trimmedWidth > 0 || trimmedHeight > 0;
      final rangeStart = trackRangeStart;
      final reference = normalizeSliderReference(referenceValue, min, max);
      final slider = Align(
        alignment: Alignment(
          _cropAlignment(bounds.left, trimmedWidth),
          _cropAlignment(bounds.top, trimmedHeight),
        ),
        widthFactor: trim ? bounds.width / resolvedDiameter : 1,
        heightFactor: trim ? bounds.height / resolvedDiameter : 1,
        child: SizedBox.square(
          dimension: resolvedDiameter,
          child: ValueControl(
            value: trackValue,
            onChanged: onTrackChanged,
            rangeStart: rangeStart,
            onRangeChanged: onTrackRangeChanged,
            min: min,
            max: max,
            normalizedReference: reference?.haptic,
            jumpToTap: jumpToTap,
            enableHapticOnTap: enableHapticOnTap,
            enableHapticOnBounds: enableHapticOnBounds,
            touchHoldDuration: touchHoldDuration,
            interactionExtent: thickness,
            focusedExtent: focusedThickness ?? thickness,
            animationDuration: animationDuration,
            animationCurve: animationCurve,
            changeThreshold: 0.001,
            behavior: HitTestBehavior.deferToChild,
            valueAt: (position) => _valueAt(position, resolvedDiameter),
            continuousDragDelta: rangeStart == null
                ? null
                : (previous, current) =>
                      _dragDelta(previous, current, resolvedDiameter),
            builder: (context, values, thickness) => CustomPaint(
              size: Size.square(resolvedDiameter),
              painter: _SliderPainter(
                diameter: resolvedDiameter,
                normalizedValue: values.end,
                normalizedRangeStart: rangeStart == null ? null : values.start,
                reference: reference?.marker,
                colors: theme.colorScheme,
                startAngle: startAngle,
                endAngle: endAngle,
                strokeWidth: thickness,
                touchWidth: touchWidth,
                activeColor: activeColor ?? theme.colorScheme.primary,
                inactiveColor:
                    inactiveColor ?? theme.colorScheme.surfaceContainerHighest,
                cap: cap,
                outlineColor: outlineColor,
                showMinimumMarker: showMinimumMarker,
              ),
            ),
          ),
        ),
      );
      return trim
          ? Align(
              widthFactor: 1,
              heightFactor: 1,
              child: ClipRect(child: slider),
            )
          : slider;
    },
  );
}

class _SliderPainter extends CustomPainter {
  final double diameter;
  final double normalizedValue;
  final double? normalizedRangeStart;
  final double? reference;
  final ColorScheme colors;
  final double startAngle;
  final double endAngle;
  final double strokeWidth;
  final double touchWidth;
  final Color activeColor;
  final Color inactiveColor;
  final Color? outlineColor;
  final bool showMinimumMarker;
  final StrokeCap cap;

  _SliderPainter({
    required this.diameter,
    required this.normalizedValue,
    required this.normalizedRangeStart,
    required this.reference,
    required this.colors,
    required this.startAngle,
    required this.endAngle,
    required this.strokeWidth,
    required this.touchWidth,
    required this.activeColor,
    required this.inactiveColor,
    required this.outlineColor,
    required this.showMinimumMarker,
    required this.cap,
  });

  double get _radius => _trackRadius(diameter, strokeWidth);

  double get _activeStart => normalizedRangeStart?.clamp(0.0, 1.0) ?? 0.0;

  double get _activeAngle =>
      startAngle + (endAngle - startAngle) * _activeStart;

  double get _activeSweep =>
      (endAngle - startAngle) *
      (normalizedValue.clamp(_activeStart, 1.0) - _activeStart);

  bool get _hasActiveArc => _activeSweep > 0.0001;

  bool get _hasMarker => showMinimumMarker || normalizedRangeStart != null;

  @override
  bool hitTest(Offset position) {
    final radius = _radius;
    if (radius == 0 || strokeWidth <= 0) return false;

    final offset = position - Offset(diameter / 2, diameter / 2);
    final halfWidth = strokeWidth / 2;
    final hasBackground = inactiveColor.a > 0;
    final visibleStart = hasBackground ? startAngle : _activeAngle;
    final visibleSweep = hasBackground ? endAngle - startAngle : _activeSweep;
    if (!hasBackground && (activeColor.a == 0 || !_hasActiveArc)) {
      return normalizedRangeStart != null &&
          activeColor.a > 0 &&
          (offset - Offset.fromDirection(_activeAngle, radius)).distance <=
              halfWidth;
    }
    if (visibleSweep <= 0) return false;

    final angle =
        (math.atan2(offset.dy, offset.dx) - visibleStart) % (2 * math.pi);
    final distance = offset.distance;
    final outerRadius = diameter / 2;
    final innerRadius = outerRadius - math.max(strokeWidth, touchWidth);
    if (angle <= visibleSweep &&
        distance > 0 &&
        distance >= innerRadius &&
        distance <= outerRadius) {
      return true;
    }

    // Only the two ends of the arc can extend beyond its angular range.
    if (visibleSweep >= 2 * math.pi || cap == StrokeCap.butt) return false;
    return _hitsCap(offset, visibleStart, radius, halfWidth, isStart: true) ||
        _hitsCap(
          offset,
          visibleStart + visibleSweep,
          radius,
          halfWidth,
          isStart: false,
        );
  }

  bool _hitsCap(
    Offset offset,
    double angle,
    double radius,
    double halfWidth, {
    required bool isStart,
  }) {
    final radial = Offset(math.cos(angle), math.sin(angle));
    final delta = offset - radial * radius;
    if (cap == StrokeCap.round) return delta.distance <= halfWidth;

    final radialDistance = delta.dx * radial.dx + delta.dy * radial.dy;
    final tangentDistance = delta.dy * radial.dx - delta.dx * radial.dy;
    final extension = isStart ? -tangentDistance : tangentDistance;
    return radialDistance.abs() <= halfWidth &&
        extension >= 0 &&
        extension <= halfWidth;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = _radius;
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

    final activeSweep = _activeSweep;
    if (_hasActiveArc) {
      canvas.drawArc(rect, _activeAngle, activeSweep, false, pAc);
    } else if (_hasMarker) {
      final marker = center + Offset.fromDirection(_activeAngle, radius);
      canvas.drawCircle(
        marker,
        math.min(4.0, strokeWidth / 4),
        Paint()..color = activeColor,
      );
    }

    final outline = outlineColor;
    if (outline != null && strokeWidth >= 2) {
      // Clear the center of the outline on its own layer so a translucent
      // track keeps its intended color and opacity.
      canvas.saveLayer(Offset.zero & size, Paint());
      canvas.drawArc(
        rect,
        startAngle,
        sweep,
        false,
        Paint()
          ..color = outline
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeCap = cap,
      );
      canvas.drawArc(
        rect,
        startAngle,
        sweep,
        false,
        Paint()
          ..blendMode = BlendMode.clear
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth - 2
          ..strokeCap = cap,
      );
      canvas.restore();
    }

    final reference = this.reference;
    if (reference != null && strokeWidth > 0) {
      final marker =
          center + Offset.fromDirection(startAngle + sweep * reference, radius);
      paintSliderReference(
        canvas,
        marker,
        math.min(5.0, strokeWidth / 3),
        colors,
      );
    }
  }

  @override
  bool shouldRepaint(_SliderPainter old) => true;
}
