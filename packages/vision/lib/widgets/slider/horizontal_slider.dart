import 'package:material_ui/material_ui.dart';

import '../value_control.dart';
import 'linear_slider.dart';

class HorizontalSlider extends StatelessWidget {
  final double value;
  final ValueChanged<double>? onChanged;
  final double min, max;

  /// Independent track marker in the same units as min and max.
  final double? referenceValue;
  final bool jumpToTap, enableHapticOnTap, enableHapticOnBounds;
  final Color? activeColor, inactiveColor;
  final bool showMinimumMarker;

  /// Omitted dimensions fill bounded parent constraints.
  /// Unbounded dimensions fall back to the default track size.
  final double? width, height;

  /// Track thickness across the direction of travel.
  final double? thickness, focusedThickness;
  final double? focusedHeight;
  final double borderRadius;
  final Duration animationDuration;

  /// Touch must stay on the slider for this long. Zero starts immediately.
  final Duration touchHoldDuration;
  final Curve animationCurve;

  const HorizontalSlider({
    super.key,
    required this.value,
    this.onChanged,
    this.referenceValue,
    this.min = 0.0,
    this.max = 1.0,
    this.jumpToTap = true,
    this.enableHapticOnTap = true,
    this.enableHapticOnBounds = true,
    this.activeColor,
    this.inactiveColor,
    this.showMinimumMarker = false,
    this.width,
    this.height,
    this.focusedHeight,
    this.thickness,
    this.focusedThickness,
    this.borderRadius = 0.0,
    this.animationDuration = const Duration(milliseconds: 300),
    this.touchHoldDuration = sliderTouchHoldDuration,
    this.animationCurve = Curves.easeOutBack,
  });

  @override
  Widget build(BuildContext context) => LinearSlider(
    axis: Axis.horizontal,
    value: value,
    onChanged: onChanged,
    min: min,
    max: max,
    referenceValue: referenceValue,
    jumpToTap: jumpToTap,
    enableHapticOnTap: enableHapticOnTap,
    enableHapticOnBounds: enableHapticOnBounds,
    activeColor: activeColor,
    inactiveColor: inactiveColor,
    showMinimumMarker: showMinimumMarker,
    width: width,
    height: thickness ?? height,
    focusedThickness: focusedThickness ?? focusedHeight,
    borderRadius: borderRadius,
    animationDuration: animationDuration,
    touchHoldDuration: touchHoldDuration,
    animationCurve: animationCurve,
  );
}
