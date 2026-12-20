import 'dart:math';

import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue_flutter_ui/utils/widget_properties.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vision/widgets/slider/circular_slider.dart';
import 'package:vision/widgets/value_control.dart';

/// CircularSlider widget function
final Ir circularSlider = IrNativeFunc(circularSliderImpl);

/// CircularSlider implementation
Eval<Ir> circularSliderImpl(Ir props) =>
    _createCircularSlider(WidgetProperties(props));

/// Create CircularSlider widget from properties
Eval<Ir> _createCircularSlider(WidgetProperties properties) {
  return getRuntime().bind((runtime) {
    final sliderWidget = CircularSlider(
      value: properties.getDouble('value') ?? 0,
      thickness: properties.getDouble('thickness'),
      focusedThickness: properties.getDouble('focused-thickness'),
      touchHoldDuration:
          properties.getValue<Duration>('touch-hold-duration') ??
          sliderTouchHoldDuration,
      min: properties.getDouble('min') ?? 0,
      max: properties.getDouble('max') ?? 1,
      onChanged: properties.getCallback<double>('on-changed')?.call(runtime),
      activeColor: properties.getColor('active-color'),
      inactiveColor: properties.getColor('inactive-color'),
      outlineColor: properties.getColor('outline-color'),
      showMinimumMarker: properties.getBool('show-minimum-marker') ?? false,
      startAngle: properties.getDouble('start-angle') ?? -pi * 1.25,
      endAngle: properties.getDouble('end-angle') ?? pi * 0.25,
      diameter: properties.getDouble('diameter'),
      trimEmptySpace: properties.getBool('trim-empty-space') ?? false,
      width: properties.getDouble('width'),
      focusedWidth: properties.getDouble('focused-width'),
      cap: properties.getValue<StrokeCap>('border-radius') ?? StrokeCap.round,
      enableHapticOnTap: properties.getBool('enable-haptic-on-tap') ?? true,
      enableHapticOnBounds:
          properties.getBool('enable-haptic-on-bounds') ?? true,
    );

    final side = properties.getWidget('side');
    final label = properties.child;
    final Widget result;
    if (side != null) {
      result = sliderWidget.withSide(
        side: side,
        label: label,
        spacing: properties.getDouble('spacing') ?? 0,
        bottomInset: properties.getDouble('side-bottom-inset') ?? 0,
      );
    } else if (label != null) {
      result = Stack(
        alignment: Alignment.center,
        children: [sliderWidget, label],
      );
    } else {
      result = sliderWidget;
    }
    return Eval.pure(IrNativeValue(Value(result)));
  });
}
