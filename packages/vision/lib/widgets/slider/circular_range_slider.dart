import 'package:flutter/widgets.dart';

import '../value_control.dart';
import 'circular_slider.dart';

/// A circular slider whose active arc runs between two adjustable endpoints.
/// Rebuild with the pair reported by [onChanged] to update the selection.
class CircularRangeSlider extends CircularSliderBase {
  final SliderRange values;
  final ValueChanged<SliderRange>? onChanged;

  const CircularRangeSlider({
    super.key,
    required this.values,
    this.onChanged,
    super.referenceValue,
    super.diameter,
    super.trimEmptySpace,
    super.min = 0,
    super.max = 1,
    super.thickness,
    super.focusedThickness,
    super.width,
    super.focusedWidth,
    super.startAngle,
    super.endAngle,
    super.activeColor,
    super.inactiveColor,
    super.outlineColor,
    super.cap,
    super.animationDuration,
    super.touchHoldDuration,
    super.animationCurve,
    super.jumpToTap,
    super.enableHapticOnTap,
    super.enableHapticOnBounds,
  }) : assert(min <= max);

  @override
  double get trackValue => values.end.clamp(trackRangeStart, max);

  @override
  double get trackRangeStart => values.start.clamp(min, max);

  @override
  ValueChanged<SliderRange>? get onTrackRangeChanged =>
      min == max ? null : onChanged;
}
