import 'package:flutter/widgets.dart';

import '../value_control.dart';
import 'linear_slider.dart';

export '../value_control.dart' show SliderRange;

/// A horizontal slider whose filled track runs between two adjustable ends.
/// Rebuild with the pair reported by [onChanged] to update the selection.
class HorizontalRangeSlider extends StatelessWidget {
  final SliderRange values;
  final ValueChanged<SliderRange>? onChanged;
  final double min, max;

  /// Independent track marker in the same units as min and max.
  final double? referenceValue;
  final double? width, height;
  final double? thickness, focusedThickness, focusedHeight;
  final Color? activeColor, inactiveColor;
  final bool jumpToTap, enableHapticOnTap, enableHapticOnBounds;
  final double borderRadius;
  final Duration animationDuration, touchHoldDuration;
  final Curve animationCurve;

  const HorizontalRangeSlider({
    super.key,
    required this.values,
    this.onChanged,
    this.referenceValue,
    this.min = 0,
    this.max = 1,
    this.width,
    this.height,
    this.thickness,
    this.focusedThickness,
    this.focusedHeight,
    this.activeColor,
    this.inactiveColor,
    this.jumpToTap = true,
    this.enableHapticOnTap = true,
    this.enableHapticOnBounds = true,
    this.borderRadius = 0,
    this.animationDuration = const Duration(milliseconds: 300),
    this.touchHoldDuration = sliderTouchHoldDuration,
    this.animationCurve = Curves.easeOutBack,
  }) : assert(min <= max);

  @override
  Widget build(BuildContext context) {
    final start = values.start.clamp(min, max);
    return LinearSlider(
      axis: Axis.horizontal,
      value: values.end.clamp(start, max),
      rangeStart: start,
      onChanged: null,
      onRangeChanged: min == max ? null : onChanged,
      min: min,
      max: max,
      referenceValue: referenceValue,
      width: width,
      height: thickness ?? height,
      focusedThickness: focusedThickness ?? focusedHeight,
      activeColor: activeColor,
      inactiveColor: inactiveColor,
      borderRadius: borderRadius,
      jumpToTap: jumpToTap,
      enableHapticOnTap: enableHapticOnTap,
      enableHapticOnBounds: enableHapticOnBounds,
      animationDuration: animationDuration,
      touchHoldDuration: touchHoldDuration,
      animationCurve: animationCurve,
    );
  }
}
