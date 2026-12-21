import 'dart:math';

import 'package:glue/error.dart';
import 'package:glue/eval.dart';
import 'package:glue/ir.dart';
import 'package:glue_flutter_ui/utils/widget_properties.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vision/widgets/slider/circular_range_slider.dart';
import 'package:vision/widgets/slider/circular_slider.dart';
import 'package:vision/widgets/value_control.dart';

/// CircularSlider widget function
final Ir circularSlider = IrNativeFunc(circularSliderImpl);

/// Creates a circular slider whose `on-changed` receives `[start end]`.
final Ir circularRangeSlider = IrNativeFunc((Ir props) {
  final properties = WidgetProperties(props);
  final min = properties.getDouble('min') ?? 0.0;
  final max = properties.getDouble('max') ?? 1.0;
  final start = properties.getDouble('start') ?? min;
  final end = properties.getDouble('end') ?? max;
  if (!(max - min).isFinite || !(min <= start && start <= end && end <= max)) {
    return throwError(
      wrongArgumentType([
        'Expected finite values with min <= start <= end <= max',
      ]),
    );
  }

  return getRuntime().bind((runtime) {
    final onChanged = properties
        .getCallback<IrList>('on-changed')
        ?.call(runtime);
    final slider = CircularRangeSlider(
      referenceValue: properties.getDouble('reference-value'),
      key: properties.key,
      values: (start: start, end: end),
      min: min,
      max: max,
      onChanged: onChanged == null
          ? null
          : (values) =>
                onChanged(IrList([IrFloat(values.start), IrFloat(values.end)])),
      thickness: properties.getDouble('thickness'),
      focusedThickness: properties.getDouble('focused-thickness'),
      touchHoldDuration:
          properties.getValue<Duration>('touch-hold-duration') ??
          sliderTouchHoldDuration,
      activeColor: properties.getColor('active-color'),
      inactiveColor: properties.getColor('inactive-color'),
      outlineColor: properties.getColor('outline-color'),
      startAngle: properties.getDouble('start-angle') ?? -pi * 1.25,
      endAngle: properties.getDouble('end-angle') ?? pi * 0.25,
      diameter: properties.getDouble('diameter'),
      trimEmptySpace: properties.getBool('trim-empty-space') ?? false,
      width: properties.width,
      focusedWidth: properties.getDouble('focused-width'),
      cap: properties.getValue<StrokeCap>('border-radius') ?? StrokeCap.round,
      jumpToTap: properties.getBool('jump-to-tap') ?? true,
      enableHapticOnTap: properties.getBool('enable-haptic-on-tap') ?? true,
      enableHapticOnBounds:
          properties.getBool('enable-haptic-on-bounds') ?? true,
    );
    final result = _decorateSlider(properties, slider, slider.withSide);
    return Eval.pure(IrNativeValue(Value(result)));
  });
});

/// CircularSlider implementation
Eval<Ir> circularSliderImpl(Ir props) =>
    _createCircularSlider(WidgetProperties(props));

/// Create CircularSlider widget from properties
Eval<Ir> _createCircularSlider(WidgetProperties properties) {
  return getRuntime().bind((runtime) {
    final sliderWidget = CircularSlider(
      referenceValue: properties.getDouble('reference-value'),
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

    final result = _decorateSlider(
      properties,
      sliderWidget,
      sliderWidget.withSide,
    );
    return Eval.pure(IrNativeValue(Value(result)));
  });
}

Widget _decorateSlider(
  WidgetProperties properties,
  Widget slider,
  Widget Function({
    required Widget side,
    Widget? label,
    double spacing,
    double bottomInset,
  })
  withSide,
) {
  final side = properties.getWidget('side');
  final label = properties.child;
  if (side != null) {
    return withSide(
      side: side,
      label: label,
      spacing: properties.getDouble('spacing') ?? 0,
      bottomInset: properties.getDouble('side-bottom-inset') ?? 0,
    );
  }
  return label == null
      ? slider
      : Stack(alignment: Alignment.center, children: [slider, label]);
}
